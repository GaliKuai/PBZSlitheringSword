local M={}
local ATTACK='/Script/SGameCombatSystem.BulletAttackModule:'
local MODULE='/Script/SGameCombatSystem.BulletModuleBase:'
local CLASS='/Script/PBZCombatAsset.PBZ_BulletAttackModule'
local HAS_TAG='/Script/SGameCombatSystem.BulletInterface:HasMatchingTag'
local DATA_HOLDER='/Script/SGameCombatSystem.BulletAttackDataHolder'
local CAUSE=DATA_HOLDER..':GetDamageCause'
local RESTART='/Game/PBZContent/Blueprint/BP_GameInstance.BP_GameInstance_C:EndPBZLoadingScreen'
local damageTags={'Damage.Attack.Target.PhysicalDamage','Damage.Attack.Target.ElementDamage',
    'Damage.Attack.Target.AngerDamage'}
local excludedTags={'Damage.Feature.ElementalConvert.FogTick','Damage.Feature.ElementalConvert.GroundTick'}

function M.new(N,live,window,blue)
    local s={hooks={},rows={},frames={},serial=0}
    local function clearLedger()
        if s.state and s.state.generation==s.generation then
            for _,row in pairs(s.rows) do s.state:closeHit(row.id) end
        end
        s.rows={}
        s.frames={}
        s.state=nil
        s.untilTime=nil
    end
    local function validScope(c,state)
        return c and c.alive and c.scope==state.scope and c.now>=state.now
    end
    local function candidate()
        return blue:activeState() or window.core or live
    end
    function s:clear()
        if self.state and self.state.mode=='gold' and self.state.generation==self.generation then
            self.state:clearColor('gold player scope changed')
        end
        clearLedger()
        self.guardHeld=false
        self.guardScope=nil
        self.charging=nil
    end
    function s:activeState()
        local state=self.state
        return state and state.generation==self.generation and state.mode=='gold' and state or nil
    end
    function s:hasWork()
        return self.state~=nil
    end
    local function prime(c,state)
        if not s.ready or not validScope(c,state) then return false end
        state.goldRuntimeReady=true
        state.goldGuard=s.guardScope==c.scope and s.guardHeld==true
        return true
    end
    function s:guard(c,held)
        local state=self:activeState() or candidate()
        if not self.ready or not c or not c.alive then return end
        if not validScope(c,state) then
            self.guardScope=c.scope
            self.guardHeld=held
            return
        end
        -- Account for elapsed charge with the old physical input before the edge.
        if state:canChargeGold() then state:advance(c.now) end
        self.guardScope=c.scope
        self.guardHeld=held
        if state:setGoldGuard(held) then
            clearLedger()
            self.state=state
            self.generation=state.generation
            self.untilTime=state.goldUntil
            N.log(('GOLD activated energy=%d duration=%g multiplier=x%g'):format(
                state.energy,state.cfg.goldActiveSeconds,state.cfg.goldMultiplier))
        end
    end
    function s:update(c)
        local state=self.state
        if state then
            if not validScope(c,state) or state.generation~=self.generation then
                self:clear()
            elseif c.now>=self.untilTime then
                state:advance(c.now)
                clearLedger()
                N.log('GOLD duration completed')
            elseif state.mode~='gold' and state.reason~='gold spent' then
                clearLedger()
            end
        end
        state=self:activeState() or candidate()
        if not prime(c,state) then return end
        if state:canChargeGold() then
            state:advance(c.now)
            local status=state.charge>=1 and 'full' or state.charge>0 and state:goldHeld() and 'charging' or nil
            if status and status~=self.charging then N.log('GOLD charge '..status) end
            self.charging=status
        else
            self.charging=nil
        end
    end
    local function close(bullet)
        if not N.valid(bullet) then return end
        local address=bullet:GetAddress()
        local row=s.rows[address]
        if not row or not N.sameRef(row.bullet,bullet) then return end
        row.closed=true
        s.rows[address]=nil
        if row.inFlight==0 then row.state:closeHit(row.id) end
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
    local function startHit(frame,module,target,cause)
        local state=s.state
        if not state or not s.untilTime or not N.valid(target) or disallowedCause(cause) then return end
        if N.path(module:GetClass())~=CLASS then return end
        local bullet=N.object(module.Bullet)
        if not N.valid(bullet) then return end
        local address=bullet:GetAddress()
        local row=s.rows[address]
        if not row and (state.mode~='gold' or state.goldLeft-state.reserved<=0) then return end
        local c=N.context()
        if not validScope(c,state) or c.now>=s.untilTime or state.generation~=s.generation then return end
        if state.mode=='gold' then state:advance(c.now) end
        local pawn=N.ref(c.pawn)
        if N.sameRef(pawn,target) or not N.sameRef(N.ref(c.world),target:GetWorld())
            or not N.sameRef(pawn,N.object(bullet.BulletOwnerAvatar)) then return end
        local ability=N.object(bullet.BulletSourceAbility)
        if not N.valid(ability) or type(ability.ActivationCount)~='number'
            or not N.sameRef(pawn,ability:GetAvatarActorFromActorInfo()) then return end
        local data=N.object(module.BulletData)
        if not N.valid(data) then return end
        if s.system:DoesImplementInterface(data,s.dataHolder) and disallowedCause(s.getCause(data)) then return end
        for _,tag in ipairs(s.exclusions) do if s.hasTag(bullet,tag,false) then return end end
        local hp,shachi=snapshot(target)
        if not hp or hp<=0 then return end
        if row and (not N.sameRef(row.bullet,bullet) or not N.sameRef(row.ability,ability)
            or not N.sameRef(row.data,data)) then
            if row.inFlight>0 then return end
            row.state:closeHit(row.id)
            s.rows[address]=nil
            row=nil
        end
        if not row then
            if state.mode~='gold' or state.goldLeft-state.reserved<=0 then return end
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
        row.inFlight=row.inFlight+1
        frame.row=row
        frame.plan=plan
        frame.target=N.ref(target)
        frame.health=hp
        frame.shachi=shachi
    end
    function s:scale(module,output)
        local frame=self.frames[#self.frames]
        if not frame or not frame.plan or not N.sameRef(frame.module,module) then return end
        local data=N.unwrap(output)
        local edits={}
        for i,tag in ipairs(self.damageKeys) do
            if data:Contains(tag) then
                local ref=data:Find(tag)
                local value=ref:get()
                if type(value)=='number' and value>0 and value<math.huge then
                    edits[#edits+1]={ref=ref,stock=value,scale=i==3 and frame.plan.shachi or frame.plan.hp}
                end
            end
        end
        if #edits==0 then return end
        local ok,why=pcall(function()
            for _,edit in ipairs(edits) do edit.ref:set(edit.stock*edit.scale) end
        end)
        if not ok then
            for _,edit in ipairs(edits) do pcall(edit.ref.set,edit.ref,edit.stock) end
            error(why)
        end
        frame.scaled=true
    end
    local function finishHit(frame)
        local row=frame.row
        if not row then return end
        row.inFlight=row.inFlight-1
        local ok,err=pcall(function()
            local target=frame.scaled and N.resolve(frame.target)
            if not target or frame.plan.committed then return end
            local hp,shachi=snapshot(target)
            local hpLoss=hp and frame.health-hp or 0
            local shachiLoss=shachi and frame.shachi and frame.shachi-shachi or 0
            if (hpLoss>0 or shachiLoss>0) and row.state:confirmHit(row.id,true) then
                N.log(('GOLD damage confirmed segment=%d activation=%d energy=%d hp_loss=%g shachi_loss=%g'):format(
                    row.id,row.activation,row.state.energy,math.max(0,hpLoss),math.max(0,shachiLoss)))
            end
        end)
        if row.inFlight==0 and (row.closed or not frame.plan.committed) then
            row.state:closeHit(row.id)
            if s.rows[row.address]==row then s.rows[row.address]=nil end
        end
        if not ok then error(err) end
    end
    function s:install()
        local function readTag(name) return {TagName=FName(name)} end
        self.hasTag=self.hasTag or N.find(HAS_TAG)
        self.getCause=self.getCause or N.find(CAUSE)
        self.dataHolder=self.dataHolder or N.find(DATA_HOLDER)
        self.system=self.system or N.find('/Script/Engine.Default__KismetSystemLibrary')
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
            if N.path(module:GetClass())==CLASS then close(N.object(module.Bullet)) end
        end
        local initialized=hook(MODULE..'OnBulletInitialized',true,noop,lifespan)
        local reactivated=hook(MODULE..'OnBulletReactivated',true,noop,lifespan)
        local deactivated=hook(MODULE..'OnBulletDeactivated',true,noop,lifespan)
        local restart=hook(RESTART,false,function()s:clear()end)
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
        self.ready=initialized and reactivated and deactivated and restart and data
            and direct and custom and colliding and self.getCause~=nil and self.hasTag~=nil
            and self.dataHolder~=nil and self.system~=nil
        if self.ready then N.log('GOLD damage transaction hooks registered') end
    end
    return s
end

return M
