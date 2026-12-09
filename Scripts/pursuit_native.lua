-- Native executor for an explicitly supplied target. No asset edits, array
-- traversal, target reselection, input injection, or resource refunds.
local M={}
local EXECUTION_CLASS='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C'
local ROOT=EXECUTION_CLASS..':'
local CLOSE='Execution.Type.Combat.ShachiWeapon.'
local REMOTE='Execution.Type.CombatFar.ShachiWeapon.'
local function weaponConfig(folder,name)
    name=name or 'Weapon_'..folder
    return '/PBZCombatAsset/ActorData/Players/Hun/ShaqiWeapon/'..folder..'/'..name..'.'..name
end
-- Exact rows from the shipped configs with multiple execution entries.
local PURSUIT_ROWS={
    [weaponConfig('XueDiZi')]={index=2,tag=REMOTE..'XueDiZi..ShaChi'},
    [weaponConfig('YouLongCha')]={index=2,tag=REMOTE..'YouLongCha.ShaChi'},
    [weaponConfig('TigerCannon')]={index=1,tag=CLOSE..'TigerCannon.Execution'},
}
local FLYING_KNIFE_REMOTE={
    [weaponConfig('MiaoShouFeiDao')]=REMOTE..'MiaoShouFeiDao',
    [weaponConfig('MiaoShouFeiDao','Weapon_MiaoShouFeiDao_Evlotion')]=REMOTE..'MiaoShouFeiDao.Remote',
}
local UNDERWATER_INTERACTION=weaponConfig('YouLongCha','Weapon_YouLongCha_Interact')
local THUNDER_CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/ShachiAbility/ThunderSpear/GA_ThunderSpear_Execution.GA_ThunderSpear_Execution_C'
local THUNDER_CONFIG=weaponConfig('ThunderSpear')
-- Current native ExecutionTimeline row 9 begins this montage at 1.2160954.
-- Live trace confirmed a zero-offset request idles without a montage until
-- that row. Keep the native timeline and all animation-local times intact.
local THUNDER_START=1.2160954
function M.new(cfg,PursuitModule)
    local dir=debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])')
    local N={callbacks={},hooks={},diagnostics={},equipmentEvents={}}
    function N.unwrap(x)
        local ok,t=pcall(function()return x:type()end)
        if ok and(t=='RemoteUnrealParam'or t=='LocalUnrealParam')then return x:get()end
        return x
    end
    function N.object(x)
        x=N.unwrap(x)
        local ok,t=pcall(function()return x:type()end)
        -- CurrentExecutionInfo stores actor references as FWeakObjectPtr on
        -- this build. Get() performs the native weak-index/serial resolution;
        -- never treat the wrapper itself as the actor or cache its address.
        if ok and t=='FWeakObjectPtr'then return x:Get()end
        return x
    end
    function N.valid(o)local ok,v=pcall(function()return o:IsValid()end);return ok and v==true end
    function N.path(o)if N.valid(o)then return o:GetFullName():match('^[^ ]+ (.+)$')end;return nil end
    function N.text(x)if type(x)=='string'then return x end;return x:ToString()end
    function N.find(path)local o=StaticFindObject(path);if N.valid(o)then return o end end
    function N.log(message)print('[PBZSlitheringSword] PURSUIT '..tostring(message)..'\n')end
    local function tag(x)return {TagName=FName(x)}end
    local function lib(x)return assert(N.find('/Script/'..x),'native library missing: '..x)end
    local function same(a,b)return N.valid(a)and N.valid(b)and a:GetAddress()==b:GetAddress()and N.path(a)==N.path(b)end
    function N.ref(o)
        if not N.valid(o)then return end
        return {object=o,address=o:GetAddress(),path=N.path(o)}
    end
    function N.resolve(r)
        if type(r)=='table'and r.object then
            if N.valid(r.object)and r.object:GetAddress()==r.address and N.path(r.object)==r.path then return r.object end
        elseif N.valid(r)then return r end
    end
    function N.sameRef(r,o)return same(N.resolve(r),o)end
    function N.context()
        local gi=require('UEHelpers').GetGameInstance()
        if not N.valid(gi)or #gi.LocalPlayers<1 then return end
        local pc=N.unwrap(gi.LocalPlayers[1]).PlayerController
        if not N.valid(pc)or not N.valid(pc.Pawn)then return end
        local pawn=pc.Pawn;local world=pawn:GetWorld()
        local asc=lib('GameplayAbilities.Default__AbilitySystemBlueprintLibrary'):GetAbilitySystemComponent(pawn)
        if not N.valid(asc)or not N.valid(world)then return end
        return {pawn=pawn,pc=pc,asc=asc,world=world,scope=N.path(pawn)..'@'..pawn:GetAddress()..'/'..world:GetAddress()..'/'..asc:GetAddress(),
            now=lib('Engine.Default__GameplayStatics'):GetTimeSeconds(pawn),alive=pawn.AttributeSetBase.Health.CurrentValue>0}
    end
    local function component(c)
        local cls=N.find('/Script/PBZCombatAsset.PBZExecutionComponent')
        if cls then local o=c.pawn:GetComponentByClass(cls);if N.valid(o)then return o end end
    end
    local function equipment(c)
        local cls=N.find('/Script/SGameCombatSystem.CharacterWeaponsComponent')
        if not cls then return end
        local weapons=c.pawn:GetComponentByClass(cls);if not N.valid(weapons)then return end
        local back=lib('Engine.Default__SubsystemBlueprintLibrary'):GetWorldSubsystem(c.pawn,assert(N.find('/Script/ProjectPBZ.PBZBackPackSubsystem')))
        if not N.valid(back)then return end
        return weapons,back
    end
    local function readSlot(c,weapons,back,index)
        if type(index)~='number'or index<0 or index>=#back.ShaqiWeapons then return end
        local id=N.text(N.unwrap(back.ShaqiWeapons[index+1]))
        if id=='' or id=='None' then return {empty=true} end
        local observed=N.equipmentEvents[index]
        local config
        if observed and observed.scope==c.scope and N.sameRef(observed.component,weapons)then config=N.resolve(observed.config)end
        if not config then
            local data={}
            local accepted=weapons:GetSlotWeapon(tag('Weapon.Slot.Shachi'),index,data)
            N.diagnostics.getterAccepted=accepted
            if not accepted then return end
            config=N.unwrap(data.WeaponConfig)
        end
        if not N.valid(config)then return end
        N.diagnostics.slot={index=index,id=id,config=N.path(config)}
        return {config=config,index=index,id=id}
    end
    local function profileFor(c,slot,target)
        if not slot then return nil,false,'weapon getter unresolved'end
        if slot.empty then return nil,true end
        local config=slot.config
        local path=N.path(config)
        if path==UNDERWATER_INTERACTION then return nil,true end
        local fixed=PURSUIT_ROWS[path]
        local knifeRemote=FLYING_KNIFE_REMOTE[path]
        local rows=config.ExecutionAnims
        local count=#rows
        local index,expected=1,nil
        if fixed or knifeRemote then
            if count~=2 then return nil,false,'native pursuit row layout changed'end
            if fixed then
                index,expected=fixed.index,fixed.tag
            else
                expected=knifeRemote
                if N.valid(target)then
                    local asc=lib('GameplayAbilities.Default__AbilitySystemBlueprintLibrary'):GetAbilitySystemComponent(target)
                    if N.valid(asc)and asc:GetGameplayTagCount(tag('CharacterType.Category.Master'))>0 then
                        index,expected=2,CLOSE..'MiaoShouFeiDao'
                    end
                end
            end
        elseif count==0 then return nil,true
        elseif count~=1 then return nil,false,'unrecognized native execution row layout' end

        local row=N.unwrap(rows[index])
        local channel=N.text(row.Channel)
        local kindTag=N.text(row.ExecutionType.TagName)
        if expected and (channel~='ShachiWeapon'or kindTag~=expected)then return nil,false,'native pursuit row changed'end
        if channel~='ShachiWeapon'or (kindTag:sub(1,#CLOSE)~=CLOSE and kindTag:sub(1,#REMOTE)~=REMOTE)then return nil,true end
        local execution=N.unwrap(row.ExecutionAbility)
        if not N.valid(execution)then return nil,false,'pursuit execution class unavailable'end
        local base=assert(N.find(EXECUTION_CLASS),'pursuit execution base unavailable')
        if not execution:IsChildOf(base)then return nil,expected==nil,'execution class is outside pursuit base'end
        return {scope=c.scope,source=N.ref(config),slot=slot.index,id=slot.id,type=kindTag,
            execution=N.ref(execution),executed=N.ref(N.unwrap(row.ExecutedAbility))},true
    end
    function N.profile(c,target)
        local ok,edge,known,reason=pcall(function()
            local weapons,back=equipment(c);if not weapons then return nil,false,'equipment component unavailable'end
            local count=#back.ShaqiWeapons
            N.diagnostics.slots=weapons:GetSlotWeapons(tag('Weapon.Slot.Shachi'));N.diagnostics.backpackSlots=count
            local index=weapons:GetCurrentWeaponIndex(tag('Weapon.Slot.Shachi'),false)
            if count==0 then
                if N.diagnostics.slots==0 and index==-1 and N.softSword and N.softSword(c) then return nil,true end
                return nil,false,'weapon slots not initialized'
            end
            if count~=1 and count~=2 then return nil,false,'unexpected weapon slot count'end
            if index==-1 then
                local first=readSlot(c,weapons,back,0)
                local second=count==2 and readSlot(c,weapons,back,1)
                if first and first.empty and (count==1 or second and second.empty) then return nil,true end
                return nil,false,'current weapon index unresolved'
            end
            local first,resolved,why=profileFor(c,readSlot(c,weapons,back,index),target)
            if first or not resolved or count==1 then return first,resolved,why end
            -- Named native indices, at most two fixed slots; no slot/ability
            -- enumeration and no scan fallback.
            local nextIndex=weapons:GetNextWeaponIndex(tag('Weapon.Slot.Shachi'))
            if nextIndex==index then return nil,false,'next weapon index unresolved'end
            return profileFor(c,readSlot(c,weapons,back,nextIndex),target)
        end)
        if not ok then return nil,false,tostring(edge)end
        return edge,known,reason
    end
    function N.equipped(c,edge)
        local ok,value=pcall(function()
            local weapons,back=equipment(c);if not weapons then return false end
            local slot=readSlot(c,weapons,back,edge.slot)
            return slot and edge.scope==c.scope and slot.id==edge.id and N.sameRef(edge.source,slot.config)or false
        end)
        return ok and value==true
    end
    function N.validTarget(c,target)
        target=N.resolve(target)
        if not N.valid(target)or same(target,c.pawn)or not same(target:GetWorld(),c.world)then return false,'invalid actor/world' end
        if target.AttributeSetBase.Health.CurrentValue<=0 then return false,'target dead'end
        local distance=c.pawn:GetDistanceTo(target)
        if distance>cfg.pursuitRange then return false,'distance '..tostring(distance)..' > '..cfg.pursuitRange end
        local asc=lib('GameplayAbilities.Default__AbilitySystemBlueprintLibrary'):GetAbilitySystemComponent(target)
        if not N.valid(asc)then return false,'target ASC unavailable' end
        if asc:GetGameplayTagCount(tag('CharacterState.Stand.Invulnerable'))~=0 then return false,'target invulnerable'end
        return true
    end
    function N.lockedTarget(c)
        if lib('Engine.Default__GameplayStatics'):IsGamePaused(c.pawn)then N.log('LOCK rejected: game paused');return end
        local class=N.find('/Script/SGameCombatSystem.TargetingComponent')
        if not class then N.log('LOCK rejected: targeting class unavailable');return end
        local targeting=c.pawn:GetComponentByClass(class)
        if not N.valid(targeting)or not targeting:HasLockTarget()then N.log('LOCK rejected: no native lock');return end
        local component=N.unwrap(targeting.LockTarget.Component)
        if not N.valid(component)then N.log('LOCK rejected: native socket component invalid');return end
        local actor=component:GetOwner()
        local eligible,why=N.validTarget(c,actor)
        if eligible then return actor end
        N.log('LOCK rejected: '..tostring(why)..' target='..tostring(N.path(actor)))
    end
    function N.executionBusy(c)
        return c.asc:GetGameplayTagCount(tag('CharacterState.AbilityState.InSpecialPerform'))~=0
    end
    local function dispatchInputs(c,target,edge)
        assert(not lib('Engine.Default__GameplayStatics'):IsGamePaused(c.pawn),'game paused')
        local ec=assert(component(c),'execution component unavailable')
        assert(N.equipped(c,edge)and N.validTarget(c,target),'pursuit target/equipment changed')
        local execution=assert(N.resolve(edge.execution),'execution class expired')
        local source=assert(N.resolve(edge.source),'weapon source expired')
        return ec,{ExecutionAbility=execution,ExecutedAbility=N.resolve(edge.executed),SourceObject=source}
    end
    function N.canInterruptForPursuit(c,target,edge)
        return pcall(dispatchInputs,c,N.resolve(target),edge)
    end
    function N.forceCancelAction(c,ability)
        if not N.valid(ability) or not ability.bIsActive or not same(ability:GetAvatarActorFromActorInfo(),c.pawn) then
            return false
        end
        local activation=ability.ActivationCount
        local wasCancelable=ability.bIsCancelable
        local ok,reason=pcall(function()
            if wasCancelable==false then ability:SetCanBeCanceled(true)end
            ability:K2_CancelAbility()
        end)
        if N.valid(ability) and ability.ActivationCount==activation and ability.bIsActive then
            if wasCancelable==false and ability.bIsCancelable then ability:SetCanBeCanceled(false)end
            return false,reason
        end
        assert(ok,reason)
        return true
    end
    local function rememberEnded(r)
        if not r.nativeEndedAt or not r.executionRecord or r.pairRemembered then return end
        local record=r.executionRecord
        record.endedAt=r.nativeEndedAt
        record.ability=r.ability
        N.completedPair=record
        r.pairRemembered=true
    end
    local function completedPair(c,ec,info,executor,target,handle)
        local previous=N.completedPair
        if not previous or previous.scope~=c.scope or c.now<previous.endedAt
            or not N.sameRef(previous.component,ec) or not N.sameRef(previous.executor,executor)
            or not N.sameRef(previous.target,target) or previous.handle~=handle
            or previous.startTime~=info.StartTime then return false end
        local ability=N.resolve(previous.ability)
        return not ability or ability.bIsActive==false
    end
    local function executionPair(c,ec)
        local info=N.unwrap(ec.CurrentExecutionInfo)
        if not info then return end
        local executor,target=N.object(info.Executor),N.object(info.Target)
        if not N.valid(executor) or not N.valid(target) then return end
        if info.IsTarget==true and same(target,c.pawn) then return true,nil,'player_is_target' end
        if info.IsTarget~=false or not same(executor,c.pawn) then return end
        local handle=N.unwrap(info.ExecutionHandle)
        if not handle or type(handle.Handle)~='number' or handle.Handle<0 then return true,nil,'invalid_execution_handle' end
        local ability=N.object(lib('GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
            :GetGameplayAbilityFromSpecHandle(c.asc,{Handle=handle.Handle},{}))
        if N.valid(ability) and same(ability:GetAvatarActorFromActorInfo(),c.pawn) then
            return ability.bIsActive~=false,ability
        end
        if not N.valid(ability) and completedPair(c,ec,info,executor,target,handle.Handle) then
            return false
        end
        -- Player policy: an unresolvable executor handle does not veto an
        -- explicit pursuit handoff. Leave the record/tag intact; the native
        -- request and its activation callback still decide whether it starts.
        if not N.valid(ability)then return false,nil,'execution_ability_unresolved'end
        return true,nil,'execution_ability_avatar_mismatch'
    end
    local function interruptCurrent(c,ec,r)
        local paired,owner,reason
        if N.executionBusy(c) then paired,owner,reason=executionPair(c,ec) end
        if paired and not owner then
            -- A montage owner is not enough to identify who owns a paired execution.
            N.log('PURSUIT pair failure serial='..tostring(r and r.serial)..' reason='..tostring(reason))
            error('active execution pair has no local executor ability',0)
        end
        local montage=c.asc.LocalAnimMontageInfo
        local current=owner and owner.bIsActive and owner or montage and N.object(montage.AnimatingAbility)
        if N.valid(current) and current.bIsActive and same(current:GetAvatarActorFromActorInfo(),c.pawn) then
            assert(N.forceCancelAction(c,current),'current local action did not cancel: '..tostring(N.path(current)))
        end
        if N.executionBusy(c) then
            assert(not executionPair(c,ec),'paired execution is still active after interruption')
        end
    end
    function N.dispatch(c,target,edge,r)
        local ec,data=dispatchInputs(c,target,edge)
        local start=0
        if N.path(data.ExecutionAbility)==THUNDER_CLASS then
            assert(N.path(data.SourceObject)==THUNDER_CONFIG
                and edge.type=='Execution.Type.Combat.ShachiWeapon.ThunderSpear'
                and not N.valid(data.ExecutedAbility),'Thunder Spear pursuit profile differs')
            start=THUNDER_START
        end
        if r.token and r.token.interruptCurrent then
            interruptCurrent(c,ec,r)
            ec,data=dispatchInputs(c,target,edge)
        else assert(not N.executionBusy(c),'another execution is active') end
        r.component=N.ref(ec);r.spiritBefore=c.pawn.AttributeSetBase.SpiritShadow.CurrentValue
        -- This primitive takes a concrete target; it does not consult the old
        -- health/red-light window or the player's currently selected enemy.
        N.completedPair=nil -- A new native request supersedes the previous completion.
        ec:PlayExactExecution(data,target,start)
        local after=c.pawn.AttributeSetBase.SpiritShadow.CurrentValue
        N.log('PURSUIT RESOURCE dispatch serial='..tostring(r.serial)..' weapon='..tostring(edge.id)
            ..' before='..tostring(r.spiritBefore)..' after='..tostring(after))
        local observed=ec.CurrentExecutionInfo
        local captured,why=pcall(function()
            local handle=N.unwrap(observed.ExecutionHandle)
            if observed.IsTarget==false and same(N.object(observed.Executor),c.pawn)
                and N.sameRef(r.target,N.object(observed.Target)) and handle and type(handle.Handle)=='number'
                and handle.Handle>=0 and type(observed.StartTime)=='number' then
                r.executionRecord={scope=c.scope,component=r.component,executor=N.ref(c.pawn),target=r.target,
                    handle=handle.Handle,startTime=observed.StartTime}
                rememberEnded(r)
            else N.log('PURSUIT execution record unavailable serial='..r.serial)end
        end)
        if not captured then N.log('PURSUIT execution record failed serial='..r.serial..': '..tostring(why))end
        assert(after>=r.spiritBefore,'native pursuit unexpectedly spent SpiritShadow; module must remain gated')
    end
    function N.matches(c,a,info,r)
        if not N.valid(a)or not N.sameRef(r.edge.execution,a:GetClass())then return false,'execution class'end
        if not same(a:GetAvatarActorFromActorInfo(),c.pawn)then return false,'avatar'end
        if not N.sameRef(r.edge.source,a['Weapon Config'])then return false,'weapon source'end
        if not info or info.isTarget then return false,'execution side'end
        if not same(info.executor,c.pawn)then return false,'executor'end
        if not N.sameRef(r.target,info.target)then return false,'target'end
        if type(info.activation)~='number'then return false,'activation count'end
        return true
    end
    function N.release(r)
        r.released=true -- no global or shared-resource leases
    end
    function N.completed(c,r)
        local after=c.pawn.AttributeSetBase.SpiritShadow.CurrentValue
        N.log('PURSUIT RESOURCE completion serial='..tostring(r.serial)
            ..' before='..tostring(r.spiritBefore)..' after='..tostring(after))
        if type(r.spiritBefore)~='number'or after<r.spiritBefore then
            N.log('completion audit failed: native SpiritShadow decreased; no energy fee settled')
            return false
        end
        return true
    end
    function N.ended(c,r,cancelled)
        if N.resourceTrace then
            local ok,why=pcall(N.resourceTrace.ended,N.resourceTrace,c,r,cancelled)
            if not ok then N.log('PURSUIT DEBIT end read failed: '..tostring(why))end
        end
        r.nativeEndedAt=c.now
        rememberEnded(r)
    end
    function N.cancelOwned(c,r)
        local a=N.resolve(r.ability)
        if a and a.ActivationCount==r.activation and same(a:GetAvatarActorFromActorInfo(),c.pawn)and a.bIsActive then a:K2_CancelAbility()end
    end
    local pursuit=(PursuitModule or dofile(dir..'pursuit.lua')).new(N)
    local function info(a)
        local value=a['Execution Info']
        return {target=N.object(value.Target),executor=N.object(value.Executor),isTarget=value.IsTarget==true,activation=a.ActivationCount}
    end
    local function abilityEvent(event,context,cancelled)
        local r=pursuit.pending;if not r then return end
        local ok,err=pcall(function()
            local a=N.unwrap(context)
            if not N.valid(a)then return end
            if not N.sameRef(r.edge.execution,a:GetClass())then return end
            local c=N.context();if not c then return end
            if event=='end'then
                pursuit:ended(c,a,{activation=a.ActivationCount},N.unwrap(cancelled)==true)
            else
                local value=info(a)
                pursuit:activated(c,a,value)
            end
        end)
        if not ok then N.log('callback failure: '..tostring(err));pursuit:cancel(nil,'native read failure')end
    end
    function N.install()
        local equipmentPath='/Script/SGameCombatSystem.CharacterWeaponsComponent:SetSlotWeapon'
        if not N.hooks[equipmentPath]then
            local f=N.find(equipmentPath)
            if f then
                assert((f:GetFunctionFlags()&0x400)~=0,'SetSlotWeapon is no longer native')
                local callback=function(context,slotArg,indexArg,configArg)
                    local ok,err=pcall(function()
                        local slot=N.unwrap(slotArg)
                        if N.text(slot.TagName)~='Weapon.Slot.Shachi'then return end
                        local component=N.unwrap(context);local c=N.context()
                        if not c or not same(component:GetOwner(),c.pawn)then return end
                        local index=N.unwrap(indexArg)
                        if index~=0 and index~=1 then return end
                        local config=N.unwrap(configArg)
                        N.equipmentEvents[index]={scope=c.scope,component=N.ref(component),config=N.ref(config)}
                    end)
                    if not ok then N.log('equipment event failure: '..tostring(err))end
                end
                local pre=function()end
                N.callbacks[#N.callbacks+1]=pre;N.callbacks[#N.callbacks+1]=callback
                RegisterHook(equipmentPath,pre,callback);N.hooks[equipmentPath]=true
            end
        end
        for _,event in ipairs({'K2_ActivateAbility','K2_OnEndAbility'})do
            local path=ROOT..event
            if not N.hooks[path]then
                local f=N.find(path)
                if f then
                    assert((f:GetFunctionFlags()&0x400)==0,'execution blueprint hook became native; refusing guessed ABI')
                    local callback=function(context,cancelled)
                        abilityEvent(event=='K2_ActivateAbility'and'activate'or'end',context,cancelled)
                    end
                    N.callbacks[#N.callbacks+1]=callback;RegisterHook(path,callback);N.hooks[path]=true
                end
            end
        end
        local timelinePath='/Script/LegoAbility.LegoAbility:PlayTimeline'
        if not N.hooks[timelinePath]and N.find(timelinePath)then
            assert((N.find(timelinePath):GetFunctionFlags()&0x400)~=0,'PlayTimeline native ABI changed')
            local pre=function(context)
                if N.resourceTrace then
                    local ok,why=pcall(N.resourceTrace.timeline,N.resourceTrace,context)
                    if not ok then N.log('PURSUIT DEBIT timeline read failed: '..tostring(why))end
                end
                abilityEvent('timeline',context)
            end
            local post=function()end
            N.callbacks[#N.callbacks+1]=pre;N.callbacks[#N.callbacks+1]=post
            RegisterHook(timelinePath,pre,post);N.hooks[timelinePath]=true
        end
        local endPath='/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:K2_OnEndAbility'
        if not N.hooks[endPath]and N.find(endPath)then
            assert((N.find(endPath):GetFunctionFlags()&0x400)==0,'base end hook became native')
            local callback=function(context,cancelled)abilityEvent('end',context,cancelled)end
            N.callbacks[#N.callbacks+1]=callback;RegisterHook(endPath,callback);N.hooks[endPath]=true
        end
        return N.hooks[ROOT..'K2_ActivateAbility']and N.hooks[ROOT..'K2_OnEndAbility']or false
    end
    function N.activate(c,token,edge,done)
        assert(N.install(),'pursuit activation/end hooks unavailable')
        return pursuit:request(c,token,edge,done)
    end
    function N.update(c)
        if N.completedPair and (not c or not c.alive or c.scope~=N.completedPair.scope or c.now<N.completedPair.endedAt)then N.completedPair=nil end
        pursuit:update(c)
    end
    function N.restore(c)pursuit:cancel(c,'restore');N.completedPair=nil end
    N.pursuit=pursuit;return N
end
return M
