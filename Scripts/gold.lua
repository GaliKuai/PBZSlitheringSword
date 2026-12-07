local M={}
local MODULE='/Script/SGameCombatSystem.BulletModuleBase:'
local ATTACK_CLASS='/Script/SGameCombatSystem.BulletAttackModule'
local MODULE_CLASS='/Script/SGameCombatSystem.BulletModuleBase'
local HAS_TAG='/Script/SGameCombatSystem.BulletInterface:HasMatchingTag'
local DATA_HOLDER='/Script/SGameCombatSystem.BulletAttackDataHolder'
local CAUSE=DATA_HOLDER..':GetDamageCause'
local PASSIVE='/PBZCombatAsset/Prototypes/Abilities/GA_CommonUtilitiesPassive.GA_CommonUtilitiesPassive_C'
local TAKEN=PASSIVE..':OnTaken'
local RECEIVER='/Script/SGameAI.SGameTransitionHandlerProxy:OnSelfGameplayEvent'
local CALCULATE='GameplayEvent.Damage.Precalculation'
local CALCULATION_PAYLOAD='/Script/SGameAttributes.DamagePreCalculationPayload'
local PAYLOAD='/Script/SGameAttributes.DamageTakenPayload'
local RESTART='/Game/PBZContent/Blueprint/BP_GameInstance.BP_GameInstance_C:EndPBZLoadingScreen'
local damageTags={'Damage.Attack.Target.PhysicalDamage','Damage.Attack.Target.ElementDamage',
    'Damage.Attack.Target.AngerDamage'}
local excludedTags={'Damage.Feature.ElementalConvert.FogTick','Damage.Feature.ElementalConvert.GroundTick'}
local generalDamage='Damage.Damage.Target.GeneralDamage'

function M.new(N,live,window,blue,Equipment,playCue)
    local s={hooks={},rows={},pending={},blueRows={},serial=0}
    local function report(key,message,blueBinding)
        local counts=s.diagnostics
        if blueBinding then
            blueBinding.damageDiagnostics=blueBinding.damageDiagnostics or {}
            counts=blueBinding.damageDiagnostics
        end
        counts[key]=(counts[key] or 0)+1
        if counts[key]<=3 then N.log((blueBinding and 'BLUE ' or 'GOLD ')..message) end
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
        s.pending={}
        s.blueRows={}
        s.state=nil
        s.untilTime=nil
    end
    local function validScope(c,state)
        return c and c.alive and c.scope==state.scope and c.now>=state.now
    end
    local function candidate()
        return blue:activeState() or window.core or live
    end
    local function observeCharge(state)
        if not playCue then return end
        if not state or not state:canChargeGold() or not state:goldHeld() then
            s.chargeCueState=nil
        elseif s.chargeCueState~=state or s.chargeCueGeneration~=state.generation then
            s.chargeCueState=state
            s.chargeCueGeneration=state.generation
            playCue(3)
        end
    end
    local function ready(c)
        local subscription=s.subscription
        local owner=subscription and N.resolve(subscription.owner)
        return s.ready and c and c.alive and subscription and c.scope==subscription.scope
            and owner and owner.bIsActive==true and N.resolve(subscription.task)~=nil
    end
    local function unsubscribe()
        local subscription=s.subscription
        if not subscription then return end
        s.subscription=nil
        local task=N.resolve(subscription.task)
        if task then
            pcall(function()task.EventReceived:Remove(s.receiver,s.receiverMethod)end)
            task:EndTask()
        end
    end
    function s:clear()
        if self.state and self.state.mode=='gold' and self.state.generation==self.generation then
            self.state:clearColor('gold player scope changed')
        end
        clearLedger()
        unsubscribe()
        self.guardHeld=false
        self.guardScope=nil
        self.charging=nil
        self.chargeCueState=nil
    end
    function s:activeState()
        local state=self.state
        return state and state.generation==self.generation and state.mode=='gold' and state or nil
    end
    function s:hasWork()
        return self.state~=nil
    end
    local function prime(c,state)
        if not validScope(c,state) then return false end
        state.goldRuntimeReady=ready(c)==true
        state.goldInputHeld=s.guardScope==c.scope and s.guardHeld==true
        return true
    end
    function s:guard(c,held)
        local state=self:activeState() or candidate()
        if not c or not c.alive then return end
        if not validScope(c,state) then
            self.guardScope=c.scope
            self.guardHeld=held
            return
        end
        -- Account for elapsed charge with the old physical input before the edge.
        state.goldRuntimeReady=ready(c)==true
        if state:canChargeGold() then state:advance(c.now) end
        self.guardScope=c.scope
        self.guardHeld=held
        local activated=state:setGoldInput(held)
        observeCharge(state)
        if activated then
            if Equipment then
                local ok,why=pcall(Equipment.capture,N,c,state)
                if not ok then N.log('GOLD equipment capture failed: '..tostring(why)) end
            end
            clearLedger()
            self.state=state
            self.generation=state.generation
            self.untilTime=state.goldUntil
            self.diagnostics={}
            N.log(('GOLD activated energy=%d duration=%g multiplier=x%g input=guard'):format(
                state.energy,state.cfg.goldActiveSeconds,state.cfg.goldMultiplier))
            if playCue then playCue(4) end
        end
    end
    function s:update(c)
        -- Native calculation and its settlement run synchronously.
        if next(self.blueRows) then self.blueRows={} end
        if self.subscription and not ready(c) then self:clear() end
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
                    row.attempt=nil
                    self.pending[row]=nil
                    if not row.plan.committed then release(row) end
                end
            end
        end
        state=self:activeState() or candidate()
        if not prime(c,state) then observeCharge(nil);return end
        if state:canChargeGold() then
            state:advance(c.now)
            local status=state.charge>=1 and 'full' or state.charge>0 and state:goldHeld() and 'charging' or nil
            if status and status~=self.charging then N.log('GOLD charge '..status) end
            self.charging=status
        else
            self.charging=nil
        end
        observeCharge(state)
    end
    local function close(bullet)
        if not N.valid(bullet) then return end
        local address=bullet:GetAddress()
        s.blueRows[address]=nil
        local row=s.rows[address]
        if not row or not N.sameRef(row.bullet,bullet) then return end
        release(row)
    end
    local function disallowedCause(value)
        if not value then return false end
        local name=N.text(value.TagName):lower()
        return name:find('reflect',1,true) or name:find('tick',1,true)
            or name:find('damageovertime',1,true)
    end
    local function damageSource(c,module,cause)
        if not N.valid(module) or disallowedCause(cause) then return end
        if not module:IsA(s.attackClass) then return end
        local bullet=N.object(module.Bullet)
        if not N.valid(bullet) then return end
        local pawn=N.ref(c.pawn)
        if not N.sameRef(pawn,N.object(bullet.BulletOwnerAvatar)) then return end
        local ability=N.object(bullet.BulletSourceAbility)
        if not N.valid(ability) or type(ability.ActivationCount)~='number'
            or not N.sameRef(pawn,ability:GetAvatarActorFromActorInfo()) then return end
        local data=N.object(module.BulletData)
        if not N.valid(data) then return end
        if s.system:DoesImplementInterface(data,s.dataHolder) and disallowedCause(s.getCause(data)) then return end
        for _,tag in ipairs(s.exclusions) do if s.hasTag(bullet,tag,false) then return end end
        return bullet,ability,data
    end
    local function prepare(c,bullet,ability,data)
        local state=s.state
        if not state or not s.untilTime or not validScope(c,state) or c.now>=s.untilTime
            or state.generation~=s.generation or state.mode~='gold' then return end
        state:advance(c.now)
        if not state:canBoostGold() then return end
        local address=bullet:GetAddress()
        local row=s.rows[address]
        if row and (not N.sameRef(row.bullet,bullet) or not N.sameRef(row.ability,ability)
            or row.activation~=ability.ActivationCount or not N.sameRef(row.data,data)) then
            release(row)
            row=nil
        end
        if not row then
            s.serial=s.serial+1
            row={id=s.serial,state=state,bullet=N.ref(bullet),ability=N.ref(ability),data=N.ref(data),
                activation=ability.ActivationCount,address=address,move=N.path(ability:GetClass())}
            s.rows[address]=row
        end
        local plan=state:planHit(row.id,nil,true)
        if not plan or not plan.gold then
            state:closeHit(row.id)
            s.rows[address]=nil
            return
        end
        row.plan=plan
        return row
    end
    local function forEachDamageChannel(data,visit)
        data=N.unwrap(data)
        local function collect(key,value)
            key=N.unwrap(key)
            local name=type(key)=='string' and key or key and key.TagName and N.text(key.TagName)
            if name then visit(name,N.unwrap(value)) end
        end
        if type(data.ForEach)=='function' then
            data:ForEach(collect)
        else
            for key,value in pairs(data) do collect(key,value) end
        end
    end
    local function channels(data)
        local values={}
        forEachDamageChannel(data,function(name,value)
            if s.attackChannel[name] then values[name]=value end
        end)
        return values
    end
    local function equalValue(actual,expected)
        return type(actual)=='number' and math.abs(actual-expected)<=math.max(.001,math.abs(expected)*.00001)
    end
    local function scale(payload,row,target,cause)
        local ref=N.ref(payload)
        local old=row.calculation
        if old and N.sameRef(old.payload,payload) and N.sameRef(old.target,target) and old.cause==cause then
            return
        end
        row.attempt=nil
        local data=channels(payload:GetModifiedAttackData())
        local edits={}
        for i,name in ipairs(damageTags) do
            local value=data[name]
            if type(value)=='number' and value>0 and value<math.huge then
                local multiplier=i==3 and row.plan.shachi or row.plan.hp
                edits[#edits+1]={name=name,tag=s.damageKeys[i],multiplier=multiplier,before=value,expected=value*multiplier}
            end
        end
        if #edits==0 then
            report('noChannels','native attack calculation returned no positive supported channel move='..tostring(row.move),row.blueBinding)
            return
        end
        -- Register before the first native call: nested/repeated notifications
        -- must never treat an already modified value as a fresh baseline.
        local transaction={payload=ref,target=N.ref(target),cause=cause,edits=edits,processing=true}
        row.calculation=transaction
        local ok,why=pcall(function()
            for _,edit in ipairs(edits) do
                edit.touched=true
                payload:ApplyModify(edit.tag,1,edit.multiplier,false,false)
            end
            local modified=channels(payload:GetModifiedAttackData())
            for _,edit in ipairs(edits)do assert(equalValue(modified[edit.name],edit.expected),
                'native attack calculation readback differs channel='..edit.name)end
        end)
        transaction.processing=false
        if not ok then
            transaction.failed=true
            -- EGenericValueModifyType.Override=3 (SDK), exact channels only.
            -- Read back each restoration. Never claim rollback on a void call.
            local restored,reason=pcall(function()
                local modified=channels(payload:GetModifiedAttackData())
                for _,edit in ipairs(edits)do
                    if edit.touched and not equalValue(modified[edit.name],edit.before)then
                        payload:ApplyModify(edit.tag,3,edit.before,false,false)
                    end
                end
                modified=channels(payload:GetModifiedAttackData())
                for _,edit in ipairs(edits)do assert(equalValue(modified[edit.name],edit.before),'damage rollback readback differs')end
            end)
            report('calculationReadback','native calculation failed: '..tostring(why),row.blueBinding)
            if not restored then
                -- Stop further scaling after a broken native write contract.
                -- Retain the identity and observed residue for synchronous
                -- settlement, so an effective partial gold boost is not free.
                s.damageBlocked=true
                report('calculationRollback','native damage rollback failed: '..tostring(reason),row.blueBinding)
                local read,modified=pcall(function()return channels(payload:GetModifiedAttackData())end)
                if read then
                    local boost=false
                    for _,edit in ipairs(edits)do
                        edit.expected=modified[edit.name]
                        if type(edit.expected)=='number'and edit.expected>edit.before+.001 then boost=true end
                    end
                    transaction.residual=boost
                    if boost then row.attempt=transaction;if not row.blueBinding then s.pending[row]=true end end
                end
            end
            return
        end
        row.attempt=transaction
        if not row.blueBinding then
            s.pending[row]=true
            report('scaled',('native attack calculation modified segment=%d move=%s channels=%d'):format(
                row.id,tostring(row.move),#edits))
        end
    end
    local function precalculate(context,event)
        if not N.sameRef(N.ref(s.receiver),N.object(context)) then return end
        if s.probing then s.probeSeen=true;return end
        local gold=s:activeState()
        if not gold and not blue:activeState() then return end
        local data=N.unwrap(event)
        if not data or N.text(data.EventTag.TagName)~=CALCULATE then return end
        local payload=N.object(data.OptionalObject)
        if not N.valid(payload) or N.path(payload:GetClass())~=CALCULATION_PAYLOAD then return end
        local c=N.context()
        if not ready(c) then return end
        local target=N.object(payload.TargetActor)
        local pawn=N.ref(c.pawn)
        local cause=payload.DamageCause
        if not N.sameRef(pawn,N.object(payload:GetDamageSourceOwner())) or not N.valid(target)
            or N.sameRef(pawn,target) or not N.sameRef(N.ref(c.world),target:GetWorld()) then return end
        local bullet,ability,sourceData=damageSource(c,N.object(payload.DamageSource),cause)
        if not bullet then return end
        local row
        if gold then
            row=prepare(c,bullet,ability,sourceData)
        else
            local hp,shachi,binding,kind=blue:damageMultipliers(c,ability)
            if not hp then return end
            local address=bullet:GetAddress()
            row=s.blueRows[address]
            if not row or row.blueBinding~=binding or row.activation~=ability.ActivationCount
                or not N.sameRef(row.bullet,bullet) or not N.sameRef(row.ability,ability)
                or not N.sameRef(row.data,sourceData) then
                row={blueBinding=binding,kind=kind,bullet=N.ref(bullet),ability=N.ref(ability),data=N.ref(sourceData),
                    activation=ability.ActivationCount,move=N.path(ability:GetClass()),plan={hp=hp,shachi=shachi}}
                s.blueRows[address]=row
            end
        end
        if row and not s.damageBlocked then scale(payload,row,target,N.text(cause.TagName)) end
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
        local state=s:activeState()
        if not state and not next(s.blueRows) then return end
        local payload=N.object(N.unwrap(event).OptionalObject)
        if not N.valid(payload) or N.path(payload:GetClass())~=PAYLOAD then return end
        local c=N.context()
        if not ready(c) or state and (not validScope(c,state) or c.now>=s.untilTime) then return end
        local pawn=N.ref(c.pawn)
        if not N.sameRef(pawn,N.object(payload:GetDamageSourceOwner())) then return end
        local target=N.object(payload.TargetActor)
        if not N.valid(target) or N.sameRef(pawn,target) or not N.sameRef(N.ref(c.world),target:GetWorld())
            or not N.sameRef(N.ref(target),N.object(N.object(context):GetAvatarActorFromActorInfo()))
            or disallowedCause(payload.DamageCause) then return end
        local source=N.object(payload.DamageSource)
        if not N.valid(source) then
            if state then report('unreadable','damage event has no readable source') end
            return
        end
        local bullet=source:IsA(s.moduleClass) and N.object(source.Bullet) or source
        if not N.valid(bullet) then return end
        local address=bullet:GetAddress()
        local row=state and s.rows[address] or s.blueRows[address]
        if not row or not N.sameRef(row.bullet,bullet) then return end
        if row.blueBinding and blue.binding~=row.blueBinding then return end
        local ability=N.object(bullet.BulletSourceAbility)
        if not N.sameRef(row.ability,ability) or ability.ActivationCount~=row.activation then return end
        local attempt=row.attempt
        if not attempt or not N.sameRef(attempt.target,target) or attempt.cause~=N.text(payload.DamageCause.TagName) then return end
        local attackData=channels(payload:GetAttackData())
        for _,edit in ipairs(attempt.edits) do
            local actual=attackData[edit.name]
            if not equalValue(actual,edit.expected) then
                report('settlementReadback',('settled attack data differs move=%s channel=%s expected=%g actual=%s'):format(
                    tostring(row.move),edit.name,edit.expected,tostring(actual)),row.blueBinding)
                return
            end
        end
        row.attempt=nil
        if row.blueBinding then s.blueRows[address]=nil end
        s.pending[row]=nil
        if row.plan.committed then return end
        local hp,shachi=0,0
        forEachDamageChannel(payload:GetDamageData(),function(name,amount)
            if type(amount)=='number' and amount>0 and amount<math.huge then
                if name==generalDamage or name:sub(1,#generalDamage+1)==generalDamage..'.'
                    or name=='Damage.Damage.Target.TrueDamage' then
                    hp=hp+amount
                elseif name=='Damage.Damage.Target.AngerDamage' or name=='Damage.Damage.Target.TrueShachiDamage' then
                    shachi=shachi+amount
                end
            end
        end)
        if row.blueBinding then
            if hp>0 or shachi>0 then
                report('confirmed-'..row.kind,('damage confirmed move=%s hp=x%g shachi=x%g hp_loss=%g shachi_loss=%g'):format(
                    tostring(row.move),row.plan.hp,row.plan.shachi,hp,shachi),row.blueBinding)
            end
        elseif hp>0 or shachi>0 then
            confirm(row,hp,shachi,c)
        else
            release(row)
        end
    end
    function s:sync(c)
        if not self.ready or ready(c) then return end
        unsubscribe()
        if not c or not c.alive then return end
        local cls=N.find(PASSIVE)
        if not cls then return end
        local handle=self.abilityUtils:FindAbilityByClass(c.asc,cls)
        if not handle or type(handle.Handle)~='number' or handle.Handle<0 then return end
        local out={}
        local owner=N.object(self.gas:GetGameplayAbilityFromSpecHandle(c.asc,handle,out))
        if not N.valid(owner) or owner.bIsActive~=true or N.path(owner:GetClass())~=PASSIVE
            or not N.sameRef(N.ref(c.pawn),owner:GetAvatarActorFromActorInfo()) then return end
        local task=self.factory:WaitGameplayEvent(owner,self.calculationTag,c.pawn,false,true)
        if not N.valid(task) then return end
        self.subscription={scope=c.scope,owner=N.ref(owner),task=N.ref(task)}
        local ok,why=pcall(function()
            task.EventReceived:Add(self.receiver,self.receiverMethod)
            self.probing=true;self.probeSeen=false
            task.EventReceived:Broadcast({EventTag=self.calculationTag})
            assert(self.probeSeen,'native calculation delegate did not reach the Lua hook')
            task:ReadyForActivation()
        end)
        self.probing=false
        if not ok then unsubscribe();error(why) end
        N.log('GOLD subscribed to local pre-calculation; native delegate self-test passed')
    end
    function s:install()
        local function readTag(name) return {TagName=FName(name)} end
        self.hasTag=self.hasTag or N.find(HAS_TAG)
        self.getCause=self.getCause or N.find(CAUSE)
        self.dataHolder=self.dataHolder or N.find(DATA_HOLDER)
        self.attackClass=self.attackClass or N.find(ATTACK_CLASS)
        self.moduleClass=self.moduleClass or N.find(MODULE_CLASS)
        self.system=self.system or N.find('/Script/Engine.Default__KismetSystemLibrary')
        -- The class default object is rooted by Unreal. Its empty StateTree
        -- leaves the native receiver inert while the hook reads the payload.
        self.receiver=self.receiver or N.find('/Script/SGameAI.Default__SGameTransitionHandlerProxy')
        self.abilityUtils=self.abilityUtils or N.find('/Script/SGameUtils.Default__AbilityUtils')
        self.gas=self.gas or N.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
        self.factory=self.factory or N.find('/Script/GameplayAbilities.Default__AbilityTask_WaitGameplayEvent')
        self.receiverMethod=self.receiverMethod or FName('OnSelfGameplayEvent')
        self.calculationTag=self.calculationTag or readTag(CALCULATE)
        self.damageKeys=self.damageKeys or {readTag(damageTags[1]),readTag(damageTags[2]),readTag(damageTags[3])}
        self.attackChannel=self.attackChannel or {
            [damageTags[1]]=true,[damageTags[2]]=true,[damageTags[3]]=true,
        }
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
            if not s.state and not next(s.blueRows) then return end
            local module=N.object(context)
            if N.valid(module) and module:IsA(s.attackClass) then close(N.object(module.Bullet)) end
        end
        local initialized=hook(MODULE..'OnBulletInitialized',true,noop,lifespan)
        local reactivated=hook(MODULE..'OnBulletReactivated',true,noop,lifespan)
        local deactivated=hook(MODULE..'OnBulletDeactivated',true,noop,lifespan)
        local restart=hook(RESTART,false,function()s:clear()end)
        local settled=hook(TAKEN,false,taken)
        local calculation=hook(RECEIVER,true,precalculate,noop)
        self.ready=initialized and reactivated and deactivated and restart and calculation and settled
            and self.getCause~=nil and self.hasTag~=nil
            and self.dataHolder~=nil and self.attackClass~=nil and self.moduleClass~=nil and self.system~=nil
            and self.receiver~=nil and not N.valid(self.receiver.StateTreeConfig)
            and not N.valid(self.receiver.AIComponent) and not N.valid(self.receiver.StateTreeComponent)
            and not N.valid(self.receiver.RunningDecisionTree)
            and self.abilityUtils~=nil and self.gas~=nil and self.factory~=nil
        if self.ready then N.log('GOLD native calculation and damage settlement hooks registered') end
    end
    return s
end

return M
