local M={}
local ATTACK='/Script/SGameCombatSystem.BulletAttackModule:'
local MODULE='/Script/SGameCombatSystem.BulletModuleBase:'
local ATTACK_CLASS='/Script/SGameCombatSystem.BulletAttackModule'
local MODULE_CLASS='/Script/SGameCombatSystem.BulletModuleBase'
local HAS_TAG='/Script/SGameCombatSystem.BulletInterface:HasMatchingTag'
local DATA_HOLDER='/Script/SGameCombatSystem.BulletAttackDataHolder'
local CAUSE=DATA_HOLDER..':GetDamageCause'
local TAKEN='/PBZCombatAsset/Prototypes/Abilities/GA_CommonUtilitiesPassive.GA_CommonUtilitiesPassive_C:OnTaken'
local PAYLOAD='/Script/SGameAttributes.DamageTakenPayload'
local RESTART='/Game/PBZContent/Blueprint/BP_GameInstance.BP_GameInstance_C:EndPBZLoadingScreen'
local DODGE='/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge'
local damageTags={'Damage.Attack.Target.PhysicalDamage','Damage.Attack.Target.ElementDamage',
    'Damage.Attack.Target.AngerDamage'}
local excludedTags={'Damage.Feature.ElementalConvert.FogTick','Damage.Feature.ElementalConvert.GroundTick'}
local generalDamage='Damage.Damage.Target.GeneralDamage'

function M.new(N,live,window,blue)
    local s={hooks={},rows={},frames={},pending={},serial=0}
    local function report(key,message)
        local counts=s.diagnostics
        counts[key]=(counts[key] or 0)+1
        if counts[key]<=3 then N.log('GOLD '..message) end
    end
    local function release(row)
        if row.state.generation==row.plan.generation then row.state:closeHit(row.id) end
        if s.rows[row.address]==row then s.rows[row.address]=nil end
        s.pending[row]=nil
    end
    local function clearLedger()
        if s.state and s.state.generation==s.generation then
            for _,row in pairs(s.rows) do s.state:closeHit(row.id) end
        end
        s.rows={}
        s.frames={}
        s.pending={}
        s.state=nil
        s.untilTime=nil
    end
    local function validScope(c,state)
        return c and c.alive and c.scope==state.scope and c.now>=state.now
    end
    local function candidate()
        return blue:activeState() or window.core or live
    end
    local function clearInput()
        if s.inputState then
            s.inputState.goldInputHeld=false
            s.inputState.charge=0
            s.inputState=nil
        end
        s.charging=nil
    end
    function s:clear()
        if self.state and self.state.mode=='gold' and self.state.generation==self.generation then
            self.state:clearColor('gold player scope changed')
        end
        clearLedger()
        clearInput()
    end
    function s:activeState()
        local state=self.state
        return state and state.generation==self.generation and state.mode=='gold' and state or nil
    end
    function s:hasWork()
        return self.state~=nil
    end
    local function readDodge(c)
        if s.gameplay:IsGamePaused(c.pawn) then return end
        local action=N.resolve(s.dodgeInput)
        if not action then
            action=N.find(DODGE)
            if not N.valid(action) then return end
            s.dodgeInput=N.ref(action)
        end
        local input=s.inputUtils:GetSGameInputComponent(c.pawn)
        if not N.valid(input) or not N.sameRef(N.ref(c.asc),N.object(input.AbilitySystem)) then return end
        return input:IsHolding(action)==true
    end
    function s:update(c)
        local state=self.state
        if state then
            if not validScope(c,state) or state.generation~=self.generation then
                self:clear()
            elseif state.mode~='gold' then
                clearLedger()
            else
                local remaining=state.energy
                state:advance(c.now)
                if state.mode~='gold' then
                    clearLedger()
                    if state.reason=='gold timeout' then N.log('GOLD duration completed remaining='..remaining) end
                end
                -- Native damage settlement is synchronous. Unused previews and
                -- zero-damage attempts do not belong to later hits.
                for row in pairs(self.pending) do
                    if row.inFlight==0 then release(row) end
                end
            end
        end
        state=self:activeState() or candidate()
        if self.inputState~=state then clearInput() end
        if not self.ready or not validScope(c,state) then clearInput();return end
        state.goldRuntimeReady=true
        if not state:canChargeGold() then clearInput();return end
        local ok,held=pcall(readDodge,c)
        if not ok then
            if self.inputError~=tostring(held) then
                self.inputError=tostring(held)
                N.log('GOLD dodge input failed: '..self.inputError)
            end
            clearInput()
            return
        end
        if held==nil then clearInput();return end
        self.inputState=state
        -- Attribute the elapsed game time to the previously sampled input before the edge.
        state:advance(c.now)
        if state:setGoldInput(held) then
            clearInput()
            clearLedger()
            self.state=state
            self.generation=state.generation
            self.untilTime=state.goldUntil
            self.diagnostics={}
            N.log(('GOLD activated energy=%d duration=%g multiplier=x%g input=IA_Dodge'):format(
                state.energy,state.cfg.goldActiveSeconds,state.cfg.goldMultiplier))
            return
        end
        local status=state.charge>=1 and 'full' or state.charge>0 and state:goldHeld() and 'charging' or nil
        if status and status~=self.charging then N.log('GOLD charge '..status..' input=IA_Dodge') end
        self.charging=status
    end
    local function close(bullet)
        if not N.valid(bullet) then return end
        local address=bullet:GetAddress()
        local row=s.rows[address]
        if not row or not N.sameRef(row.bullet,bullet) then return end
        row.closed=true
        s.rows[address]=nil
        if row.inFlight==0 then release(row) end
    end
    local function disallowedCause(value)
        if not value then return false end
        local name=N.text(value.TagName):lower()
        return name:find('reflect',1,true) or name:find('tick',1,true)
            or name:find('damageovertime',1,true)
    end
    local function snapshot(target)
        local attr=target.AttributeSetBase
        if not N.valid(attr) then return end
        local health=attr.Health
        local shachi=attr.Shachi
        local hp=health and health.CurrentValue
        local anger=shachi and shachi.CurrentValue
        if type(hp)=='number' then return hp,type(anger)=='number' and anger or nil end
    end
    local function prepare(module,cause,c)
        local state=s.state
        if not state or not s.untilTime or not N.valid(module) or disallowedCause(cause) then return end
        if not module:IsA(s.attackClass) then return end
        local bullet=N.object(module.Bullet)
        if not N.valid(bullet) then return end
        local address=bullet:GetAddress()
        local row=s.rows[address]
        c=c or N.context()
        if not validScope(c,state) or c.now>=s.untilTime or state.generation~=s.generation then return end
        if state.mode~='gold' then return end
        state:advance(c.now)
        if not state:canBoostGold() then return end
        local pawn=N.ref(c.pawn)
        if not N.sameRef(pawn,N.object(bullet.BulletOwnerAvatar)) then return end
        local ability=N.object(bullet.BulletSourceAbility)
        if not N.valid(ability) or type(ability.ActivationCount)~='number'
            or not N.sameRef(pawn,ability:GetAvatarActorFromActorInfo()) then return end
        local data=N.object(module.BulletData)
        if not N.valid(data) then return end
        if s.system:DoesImplementInterface(data,s.dataHolder) and disallowedCause(s.getCause(data)) then return end
        for _,tag in ipairs(s.exclusions) do if s.hasTag(bullet,tag,false) then return end end
        if row and (not N.sameRef(row.bullet,bullet) or not N.sameRef(row.ability,ability)
            or row.activation~=ability.ActivationCount or not N.sameRef(row.data,data)) then
            if row.inFlight>0 then return end
            release(row)
            row=nil
        end
        if not row then
            s.serial=s.serial+1
            row={id=s.serial,state=state,bullet=N.ref(bullet),ability=N.ref(ability),data=N.ref(data),
                activation=ability.ActivationCount,inFlight=0,address=address}
            s.rows[address]=row
        end
        local plan=state:planHit(row.id,nil,true)
        if not plan or not plan.gold then
            state:closeHit(row.id)
            s.rows[address]=nil
            return
        end
        row.plan=plan
        if not plan.committed then s.pending[row]=true end
        return row
    end
    local function startHit(frame,module,target,cause)
        if not N.valid(target) then return end
        local c=N.context()
        if not c or N.sameRef(N.ref(c.pawn),target)
            or not N.sameRef(N.ref(c.world),target:GetWorld()) then return end
        local hp,shachi=snapshot(target)
        if not hp or hp<=0 then return end
        local row=prepare(module,cause,c)
        if not row then return end
        row.inFlight=row.inFlight+1
        frame.row=row
        frame.target=N.ref(target)
        frame.health=hp
        frame.shachi=shachi
    end
    function s:scale(module,output)
        if not self.state then return end
        local frame=self.frames[#self.frames]
        if frame and not N.sameRef(frame.module,module) then frame=nil end
        -- Native callers may bypass all three reflected wrappers. The attack
        -- module still owns the bullet and its exact activation.
        local row
        if frame then row=frame.row
        else row=prepare(module) end
        if not row then return end
        local data=N.unwrap(output)
        local edits={}
        for i,tag in ipairs(self.damageKeys) do
            if data:Contains(tag) then
                local ref=data:Find(tag)
                local value=ref:get()
                if type(value)=='number' and value>0 and value<math.huge then
                    edits[#edits+1]={ref=ref,stock=value,scale=i==3 and row.plan.shachi or row.plan.hp}
                end
            end
        end
        if #edits==0 then
            if row.inFlight==0 and not row.scaled then release(row) end
            return
        end
        local ok,why=pcall(function()
            for _,edit in ipairs(edits) do edit.ref:set(edit.stock*edit.scale) end
        end)
        if not ok then
            for _,edit in ipairs(edits) do pcall(edit.ref.set,edit.ref,edit.stock) end
            error(why)
        end
        row.scaled=true
        if frame then frame.scaled=true end
        report('scaled',('damage scaled segment=%d activation=%d path=%s'):format(
            row.id,row.activation,frame and frame.name or 'attack-data'))
    end
    local function confirm(row,hpLoss,shachiLoss,c)
        if hpLoss<=0 and shachiLoss<=0 then return end
        local state=row.state
        c=c or N.context()
        if s.state~=state or state.mode~='gold' or state.generation~=s.generation
            or not validScope(c,state) or c.now>=s.untilTime then return end
        state:advance(c.now)
        local confirmed,spent=state:confirmHit(row.id,true)
        if not confirmed then return end
        s.pending[row]=nil
        N.log(('GOLD damage confirmed segment=%d activation=%d spent=%s energy=%d hp_loss=%g shachi_loss=%g'):format(
            row.id,row.activation,tostring(spent),state.energy,math.max(0,hpLoss),math.max(0,shachiLoss)))
    end
    local function taken(context,event)
        local state=s.state
        if not state or state.generation~=s.generation or state.mode~='gold' then return end
        local payload=N.object(N.unwrap(event).OptionalObject)
        if not N.valid(payload) or N.path(payload:GetClass())~=PAYLOAD then return end
        local c=N.context()
        if not validScope(c,state) or c.now>=s.untilTime then return end
        local pawn=N.ref(c.pawn)
        if not N.sameRef(pawn,N.object(payload:GetDamageSourceOwner())) then return end
        local target=N.object(payload.TargetActor)
        if not N.valid(target) or N.sameRef(pawn,target) or not N.sameRef(N.ref(c.world),target:GetWorld())
            or not N.sameRef(N.ref(target),N.object(N.object(context):GetAvatarActorFromActorInfo()))
            or disallowedCause(payload.DamageCause) then return end
        local source=N.object(payload.DamageSource)
        if not N.valid(source) then
            report('unreadable','damage event has no readable source')
            return
        end
        local bullet=source:IsA(s.moduleClass) and N.object(source.Bullet) or source
        if not N.valid(bullet) then return end
        local row=s.rows[bullet:GetAddress()]
        if not row or not row.scaled then
            report('unscaled','damage event without a scaled segment source='..tostring(N.path(source:GetClass())))
            return
        end
        if row.plan.committed or not N.sameRef(row.bullet,bullet) then return end
        local ability=N.object(bullet.BulletSourceAbility)
        if not N.sameRef(row.ability,ability) or ability.ActivationCount~=row.activation then return end
        local hp,shachi=0,0
        for key,value in pairs(payload:GetDamageData()) do
            local name=N.text(key:get().TagName)
            local amount=value:get()
            if type(amount)=='number' and amount>0 and amount<math.huge then
                if name==generalDamage or name:sub(1,#generalDamage+1)==generalDamage..'.' then
                    hp=hp+amount
                elseif name=='Damage.Damage.Target.AngerDamage' or name=='Damage.Damage.Target.TrueShachiDamage' then
                    shachi=shachi+amount
                end
            end
        end
        if hp>0 or shachi>0 then
            confirm(row,hp,shachi,c)
        elseif row.inFlight==0 then
            release(row)
        end
    end
    local function finishHit(frame)
        local row=frame.row
        if not row then return end
        row.inFlight=row.inFlight-1
        local ok,err=pcall(function()
            local target=frame.scaled and N.resolve(frame.target)
            if not target or row.plan.committed then return end
            local hp,shachi=snapshot(target)
            local hpLoss=hp and frame.health-hp or 0
            local shachiLoss=shachi and frame.shachi and frame.shachi-shachi or 0
            confirm(row,hpLoss,shachiLoss)
        end)
        if row.inFlight==0 and (row.closed or not row.scaled) then
            release(row)
        end
        if not ok then error(err) end
    end
    function s:install()
        local function readTag(name) return {TagName=FName(name)} end
        self.hasTag=self.hasTag or N.find(HAS_TAG)
        self.getCause=self.getCause or N.find(CAUSE)
        self.dataHolder=self.dataHolder or N.find(DATA_HOLDER)
        self.attackClass=self.attackClass or N.find(ATTACK_CLASS)
        self.moduleClass=self.moduleClass or N.find(MODULE_CLASS)
        self.system=self.system or N.find('/Script/Engine.Default__KismetSystemLibrary')
        self.inputUtils=self.inputUtils or N.find('/Script/SGameInputSystem.Default__SGameInputUtils')
        self.gameplay=self.gameplay or N.find('/Script/Engine.Default__GameplayStatics')
        self.damageKeys=self.damageKeys or {readTag(damageTags[1]),readTag(damageTags[2]),readTag(damageTags[3])}
        self.exclusions=self.exclusions or {readTag(excludedTags[1]),readTag(excludedTags[2])}
        local function safe(path,fn)
            return function(...)
                local ok,err=pcall(fn,...)
                if not ok and s.lastError~=tostring(err) then
                    s.lastError=tostring(err)
                    N.log('GOLD hook failed '..path..' '..s.lastError)
                end
            end
        end
        local function hook(path,native,pre,post)
            if s.hooks[path] then return true end
            local fn=N.find(path)
            if not fn or ((fn:GetFunctionFlags()&0x400)~=0)~=native then return false end
            if native then RegisterHook(path,safe(path,pre),safe(path,post))
            else RegisterHook(path,safe(path,pre)) end
            s.hooks[path]=true
            return true
        end
        local function noop()end
        local function lifespan(context)
            if not s.state then return end
            local module=N.object(context)
            if N.valid(module) and module:IsA(s.attackClass) then close(N.object(module.Bullet)) end
        end
        local initialized=hook(MODULE..'OnBulletInitialized',true,noop,lifespan)
        local reactivated=hook(MODULE..'OnBulletReactivated',true,noop,lifespan)
        local deactivated=hook(MODULE..'OnBulletDeactivated',true,noop,lifespan)
        local restart=hook(RESTART,false,function()s:clear()end)
        local settled=hook(TAKEN,false,taken)
        local data=hook(ATTACK..'GetModifiedAttackData',true,noop,function(context,output)
            s:scale(N.object(context),output)
        end)
        local function damage(name,tryAttack,custom)
            return hook(ATTACK..name,true,function(context,first,_,_,cause)
                if not s.state and #s.frames==0 then return end
                local module=N.object(context)
                local frame={module=N.ref(module),name=name}
                s.frames[#s.frames+1]=frame
                local hit=N.object(first)
                if tryAttack then hit=N.valid(hit) and hit:GetOwner() or nil end
                startHit(frame,module,hit,custom and N.unwrap(cause) or nil)
            end,function(context)
                local frame=s.frames[#s.frames]
                if not frame or frame.name~=name or not N.sameRef(frame.module,N.object(context)) then return end
                s.frames[#s.frames]=nil
                finishHit(frame)
            end)
        end
        local direct=damage('DealDamageToAvatar',false,false)
        local custom=damage('DealDamageCustom',false,true)
        local colliding=damage('TryAttack',true,false)
        self.ready=initialized and reactivated and deactivated and restart and data and settled
            and direct and custom and colliding and self.getCause~=nil and self.hasTag~=nil
            and self.dataHolder~=nil and self.attackClass~=nil and self.moduleClass~=nil and self.system~=nil
            and self.inputUtils~=nil and self.gameplay~=nil
        if self.ready then N.log('GOLD damage transaction hooks registered with enemy settlement') end
    end
    return s
end

return M
