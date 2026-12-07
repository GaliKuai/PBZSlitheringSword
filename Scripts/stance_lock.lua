-- B toggles a local stance. Native deflect/dodge own their timing and results.
local M={}
local DEFLECT='/PBZDeflectSystem/Abilities/BP_PlayerDeflectPassive.BP_PlayerDeflectPassive_C:'
local STANCE='/PBZDeflectSystem/Abilities/BP_StanceAction_Base_Player.BP_StanceAction_Base_Player_C:'
local SWORD='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
local NORMAL='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword.GA_Hun_AdvancedDash_SlitheringSword_C'
local NATIVE_STANCE_DODGE='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_StanceDash_SlitheringSword.GA_Hun_StanceDash_SlitheringSword_C'
local FLOWER='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/GA_Hun_SlitheringSword_DA.GA_Hun_SlitheringSword_DA_C'
local ACTION='/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:'
local HOLD_DEFLECT='/PBZCombatAsset/Prototypes/Abilities/Base/BP_HoldDeflect_Base.BP_HoldDeflect_Base_C'
local B='/PBZInput/InputActions/IA_Execution.IA_Execution'
local B_HOLD='/PBZInput/InputActions/IA_Execution_Hold.IA_Execution_Hold'
local DODGE='/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge'
local DEFLECT_INPUT='/PBZDeflectSystem/Input/IA_Deflect.IA_Deflect'
local STANCE_INPUT='/PBZDeflectSystem/Input/IA_Stance.IA_Stance'
local INPUT_UTILS='/Script/SGameInputSystem.AbilityInputUtils:'
local LOADED='/Game/PBZContent/Blueprint/BP_GameInstance.BP_GameInstance_C:EndPBZLoadingScreen'
local function finite(x)return type(x)=='number'and x==x and math.abs(x)<math.huge end
function M.new(N,core,onGuard)
    local s={hooks={},callbacks={},rawGuard=false}
    local function same(a,b)return N.valid(a)and N.valid(b)and N.sameRef(N.ref(a),b)end
    local function owns(c,a)return c and N.valid(a)and same(a:GetAvatarActorFromActorInfo(),c.pawn)end
    local function class(a)return N.valid(a)and N.valid(a:GetClass())and N.path(a:GetClass())end
    local function has(c,name)return c.asc:GetGameplayTagCount({TagName=FName(name)})>0 end
    local function log(what)N.log('STANCE '..what)end
    -- Temporary, bounded diagnostics for the player-reported input failure.
    -- Prefix passes the production logger; observing never dispatches input.
    local function trace(event,detail)
        if (s.traceCount or 0)>=96 then return end
        s.traceEvents=s.traceEvents or{}
        if (s.traceEvents[event]or 0)>=12 then return end
        s.traceEvents[event]=(s.traceEvents[event]or 0)+1
        s.traceCount=(s.traceCount or 0)+1
        N.log('MANUAL SIDESTEP INPUT '..event..' '..tostring(detail or ''))
    end
    local function activeStance()
        local a=N.resolve(s.stance);return a and a.bIsActive and a or nil
    end
    local function inDodge(c)
        local a=N.resolve(s.dodgeAction)
        return a and a.bIsActive and a.ActivationCount==s.dodgeActivation and owns(c,a)
            or s.dodgePending and c.scope==s.dodgePending.scope and c.now<=s.dodgePending.untilTime
    end
    function s:retains(c)
        return c and c.alive and self.scope==c.scope and N.softSword(c)
            and(core.locked or self.rawGuard and(activeStance()~=nil or self.holdDodge==true))or false
    end
    local function gameBlocked(c)
        if not c or not c.alive then return true end
        local game=N.find('/Script/Engine.Default__GameplayStatics')
        if not game or game:IsGamePaused(c.pawn)or c.pc:IsMoveInputIgnored()then return true end
        return has(c,'CharacterState.Native.Sequence')or has(c,'CharacterState.AbilityState.InSpecialPerform')
            or has(c,'CharacterState.Stand.Break')or has(c,'CharacterState.Hitreact.Phase.Act')
            or has(c,'CharacterState.Hitreact.Phase.Combo')
    end
    local function nativeGuardCall(c,passive,down)
        assert(owns(c,passive),'native guard handoff owner differs')
        s.syntheticGuard=true
        local ok,why=pcall(function()
            if down then passive['On Stance Key Down'](passive)
            else passive['On Stance Key Release'](passive)end
        end)
        s.syntheticGuard=false
        if not ok then error(why,0)end
    end
    function s:restoreGuard(c)
        local handoff=self.guardHandoff
        if not handoff then return end
        if not c or not c.alive or c.scope~=handoff.scope or not self.rawGuard or not N.softSword(c)then
            self.guardHandoff=nil;return
        end
        if gameBlocked(c)then return end
        local passive=N.resolve(handoff.passive)
        if not owns(c,passive)then self.guardHandoff=nil;return end
        if passive['Stance Key Down']==true and has(c,'CharacterState.AbilityState.Stance.HoldingStanceKey')then
            self.guardHandoff=nil;return -- Native repeated down already returned ownership.
        end
        if handoff.notBefore and c.now<handoff.notBefore then return end
        if inDodge(c)or not has(c,'CharacterState.Space.Ground')then return end
        local info=c.asc.LocalAnimMontageInfo;local current=info and N.object(info.AnimatingAbility)
        if owns(c,current)and current.bIsActive and not same(current,activeStance())then return end
        -- Physical ownership and stance continuation are independent. Verify
        -- the two exact native guard actions, never synthesize a fresh press.
        local utils=N.find('/Script/SGameInputSystem.Default__SGameInputUtils')
        local component=utils and utils:GetSGameInputComponent(c.pawn)
        if not N.valid(component)then return end
        local deflect=N.find(DEFLECT_INPUT);local stanceInput=N.find(STANCE_INPUT)
        if not(N.valid(deflect)and component:IsHolding(deflect)==true
            or N.valid(stanceInput)and component:IsHolding(stanceInput)==true)then
            self.guardHandoff=nil;return
        end
        if handoff.nextAttempt and c.now<handoff.nextAttempt then return end
        if (handoff.attempts or 0)>=3 then return end
        handoff.attempts=(handoff.attempts or 0)+1;handoff.nextAttempt=c.now+.2
        nativeGuardCall(c,passive,true)
        assert(has(c,'CharacterState.AbilityState.Stance.HoldingStanceKey'),'native guard restore tag missing')
        self.guardHandoff=nil
    end
    local function selectionBlocked(c)
        if s.selectionBusy and s.selectionBusy(c)then return true,'selection_busy' end
        -- Exact known component and two named channels: do not enumerate QTE widgets.
        local cls=N.find('/Script/PBZCombatAsset.PBZExecutionComponent')
        local ec=cls and c.pawn:GetComponentByClass(cls)
        if not N.valid(ec)then return true,'execution_component_unavailable' end
        if ec:CanPerformExecution(FName('Execution'),{})==true then return true,'execution_qte' end
        if ec:CanPerformExecution(FName('ShachiWeapon'),{})==true then return true,'shachi_qte' end
        return false
    end
    function s:canToggle(c)
        if not self.ready then return false,'input_hooks_not_ready' end
        if not self.nativeDodge or not self.nativeDodge.ready then return false,'dodge_hooks_not_ready' end
        if not c or c.scope~=self.scope then return false,'player_scope' end
        if not N.softSword(c)then return false,'not_slithering_sword' end
        if gameBlocked(c)then return false,'pause_ignore_perform_hitreact_or_dead' end
        if not has(c,'CharacterState.Space.Ground')then return false,'not_ground' end
        local blocked,reason=selectionBlocked(c);if blocked then return false,reason end
        if inDodge(c)then return false,'dodge_in_progress' end
        local a=activeStance()
        if a and(a['In Deflect']==true or a['In Impact']==true)then return false,'deflect_settling' end
        local info=c.asc.LocalAnimMontageInfo;local current=info and N.object(info.AnimatingAbility)
        if owns(c,current)and current.bIsActive and current~=a and class(current)~=FLOWER then return false,'other_active_ability' end
        return true,'ready'
    end
    function s:unlock(reason,release,playExit)
        self.returnToLoop=nil;self.returnQueued=nil
        if not core.locked then return end
        core:interruptStance(reason);self.nextResume=nil;self.resumeAttempts=0
        local a=activeStance()
        if release and a then
            -- B releases only its persistent latch. If the physical guard is
            -- still held, hand the live stance back to native release handling.
            local held=reason=='B_toggle'and self.rawGuard==true
            a['Stance Key Down']=held
            if playExit and not held and a.bIsActive then a['Go To Stance Or End'](a,false,true)end
        end
        log('exit reason='..tostring(reason))
        trace('B_exit',reason)
    end
    function s:clearScope(reason)
        if self.scope then self:unlock(reason,true,false)end
        self.scope=nil;self.stance=nil;self.passive=nil;self.rawGuard=false
        self.dodgeAction=nil;self.dodgePending=nil;self.dodgeActivation=nil
        self.holdDodge=nil;self.guardHandoff=nil;self.syntheticGuard=false
        self.seen={};self.claim=nil;self.toggleQueued=nil;self.nativeDodgeQueued=nil
        self.manualRequest=nil
        self.returnToLoop=nil;self.returnQueued=nil
        self.tracePhysical=nil;self.traceFollowup=nil;self.traceInputComponent=nil;self.traceInputRetry=nil
        self.traceGuardInput=nil;self.traceGuardRetry=nil
        core:resetStanceInput()
    end
    function s:trackScope(c)
        if not c or not c.alive or c.scope~=self.scope or self.lastTime and c.now<self.lastTime then
            self:clearScope(not c and 'player_unavailable'or not c.alive and 'player_dead'or'player_scope_changed')
            self.scope=c and c.alive and c.scope or nil
        end
        self.lastTime=c and c.now
        return self.scope~=nil
    end
    function s:toggle(c)
        local allowed,reason=self:canToggle(c)
        if not allowed then trace('B_toggle_rejected',reason);return false end
        if core.locked then self:unlock('B_toggle',true,true);return true end
        local a=activeStance()
        local info=c.asc.LocalAnimMontageInfo;local current=info and N.object(info.AnimatingAbility)
        -- Only cancel the exact old Sword Blossom if the fallback polling saw
        -- this same press after the original input had already dispatched it.
        if owns(c,current)and current.bIsActive and class(current)==FLOWER then
            if not N.forceCancelAction(c,current)then return false end
        end
        core:setStanceToggle(true,'B_toggle');self.resumeAttempts=0
        self.nextResume=c.now
        if a then a['Stance Key Down']=true end
        log('enter B toggle')
        trace('B_enter','locked=true')
        return true
    end
    local function scheduleToggle(c,stamp)
        if s.toggleQueued then return false end
        local allowed,reason=s:canToggle(c)
        if not allowed then trace('B_schedule_rejected',reason);return false end
        local request={scope=c.scope,stamp=stamp};s.claim=request;s.toggleQueued=request
        ExecuteInGameThread(function()
            if s.toggleQueued~=request then return end
            s.toggleQueued=nil
            local current=N.context()
            if current and current.scope==request.scope and current.now>=request.stamp
                and current.now-request.stamp<=.12 then s:toggle(current)
            else trace('B_queue_expired','scope_or_age')end
        end)
        return true
    end
    local function readAction(c,path)
        s.inputs=s.inputs or{}
        local action=N.resolve(s.inputs[path])
        if not action then action=N.find(path);if not N.valid(action)then return end;s.inputs[path]=N.ref(action)end
        local pi=c.pc.PlayerInput;if not N.valid(pi)then return end
        if not pi.ActionInstanceData:Contains(action)then return end
        return action,N.unwrap(pi.ActionInstanceData:Find(action))
    end
    local function snapshot(c,event)
        local allowed,reason=s:canToggle(c)
        local _,instance=readAction(c,B)
        local info=c.asc.LocalAnimMontageInfo;local current=info and N.object(info.AnimatingAbility)
        local a=activeStance()
        local passive=N.resolve(s.passive)
        trace(event,('time=%s allowed=%s reason=%s locked=%s guard=%s stance=%s current=%s current_active=%s holding_tag=%s passive_down=%s B_map=%s stamp=%s trigger=%s elapsed=%s'):format(
            tostring(c.now),tostring(allowed),tostring(reason),tostring(core.locked),tostring(s.rawGuard),tostring(a~=nil),
            tostring(N.valid(current)and class(current)or 'none'),tostring(N.valid(current)and current.bIsActive==true),
            tostring(has(c,'CharacterState.AbilityState.Stance.HoldingStanceKey')),tostring(passive and passive['Stance Key Down']),tostring(instance~=nil),
            tostring(instance and instance.LastTriggeredWorldTime),tostring(instance and instance.TriggerEvent),
            tostring(instance and instance.ElapsedTriggeredTime)))
    end
    local function observePhysical(c)
        if (s.traceCount or 0)>=96 then return end
        local component=N.resolve(s.traceInputComponent)
        if not component then
            if s.traceInputRetry and c.now<s.traceInputRetry then return end
            s.traceInputRetry=c.now+1
            local utils=N.find('/Script/SGameInputSystem.Default__SGameInputUtils')
            component=utils and utils:GetSGameInputComponent(c.pawn)
            if not N.valid(component)or not same(N.object(component.AbilitySystem),c.asc)then
                trace('physical_observer_unavailable','known input component');return
            end
            s.traceInputComponent=N.ref(component)
        end
        readAction(c,B)
        local bAction=N.resolve(s.inputs and s.inputs[B])
        local guardAction=N.resolve(s.traceGuardInput)
        if not guardAction and(not s.traceGuardRetry or c.now>=s.traceGuardRetry)then
            guardAction=N.find(DEFLECT_INPUT);s.traceGuardInput=N.ref(guardAction);s.traceGuardRetry=c.now+1
        end
        if not bAction or not N.valid(guardAction)then return end
        local bDown=component:IsHolding(bAction)==true
        local guardDown=component:IsHolding(guardAction)==true
        local previous=s.tracePhysical
        if not previous then snapshot(c,'observer_ready')end
        if previous and previous.bDown~=bDown or not previous and bDown then
            snapshot(c,bDown and 'physical_B_down'or'physical_B_up')
            s.traceFollowup={at=c.now+.25,last=c.now+.85}
        end
        if previous and previous.guardDown~=guardDown or not previous and guardDown then
            snapshot(c,guardDown and 'physical_guard_down'or'physical_guard_up')
            s.traceFollowup={at=c.now+.25,last=c.now+.85}
        end
        s.tracePhysical={bDown=bDown,guardDown=guardDown}
        local follow=s.traceFollowup
        if follow and follow.at and c.now>=follow.at then snapshot(c,'after_input_025');follow.at=nil end
        if follow and c.now>=follow.last then snapshot(c,'after_input_085');s.traceFollowup=nil end
    end
    local function fresh(c,path)
        local action,instance=readAction(c,path);if not instance then return end
        local stamp=instance.LastTriggeredWorldTime
        if not finite(stamp)or stamp<=0 then return end
        s.seen=s.seen or{}
        local down=type(instance.TriggerEvent)=='number'and(instance.TriggerEvent&1)~=0
        local elapsed=instance.ElapsedTriggeredTime
        local prev=s.seen[path]
        -- Input timestamps and GameplayStatics game time can diverge after
        -- pauses/loading. Use the input stamp only for identity, never age.
        s.seen[path]={stamp=stamp,elapsed=elapsed,down=down}
        if not down or prev and prev.stamp==stamp then return end
        -- Triggered may recur while held: only rising edge or reset hold-time.
        if prev and prev.down and down and finite(elapsed)and finite(prev.elapsed)and elapsed>prev.elapsed then return end
        -- Queue expiry and claims use the local receive time in c.now's clock.
        return action,c.now
    end
    function s:consumeManualDodge(c)
        local request=self.manualRequest
        self.manualRequest=nil
        if request and request.scope==c.scope and c.now>=request.at and c.now-request.at<=.12 then return true end
        local action=fresh(c,DODGE)
        return action~=nil
    end
    function s:requestDodge(c,action)
        if not N.valid(action)or not self:retains(c)or gameBlocked(c)or not has(c,'CharacterState.Space.Ground')or inDodge(c)
            or self.selectionBusy and self.selectionBusy(c)then return false end
        if not self.nativeDodge or not self.nativeDodge.ready then return false end
        -- Prepare the private montage before cancelling stance. No added cost.
        self.nativeDodge:preload(c)
        local holding=has(c,'CharacterState.AbilityState.Stance.HoldingStanceKey')
        local passive=N.resolve(self.passive)
        if holding and not owns(c,passive)then
            trace('dodge_rejected','holding_tag_without_local_passive');return false
        end
        self.holdDodge=self.rawGuard==true
        local request={scope=c.scope,untilTime=c.now+.12};self.dodgePending=request
        local a=activeStance()
        if a and not N.forceCancelAction(c,a)then self.dodgePending=nil;self.holdDodge=nil;return false end
        if holding then
            self.guardHandoff={scope=c.scope,passive=N.ref(passive)}
            -- The passive, not the stance ability, owns HoldingStanceKey and
            -- its regeneration effect. Use its paired native release/press.
            nativeGuardCall(c,passive,false)
            assert(not has(c,'CharacterState.AbilityState.Stance.HoldingStanceKey'),'native guard handoff tag remains')
        end
        local inputClass=N.find('/Script/SGameInputSystem.AbilityInputComponent')
        local component=inputClass and c.pawn:GetComponentByClass(inputClass)
        local cls=N.find(NORMAL)or LoadAsset(NORMAL)
        local accepted=N.valid(component)and same(N.object(component.AbilitySystem),c.asc)and N.valid(cls)
            and component:ForceActivateExternalActionAbilityByClass(cls,action,-1)==true
        if not accepted then self.dodgePending=nil;self.nextResume=c.now+.10;self:restoreGuard(c)end
        N.log('MANUAL SIDESTEP native dodge request accepted='..tostring(accepted)
            ..' component='..tostring(N.valid(component))..' component_asc='..tostring(N.valid(component)and same(N.object(component.AbilitySystem),c.asc))
            ..' class='..tostring(N.valid(cls))..' holding='..tostring(has(c,'CharacterState.AbilityState.Stance.HoldingStanceKey'))
            ..' cooldown='..tostring(has(c,'CharacterState.AbilityState.Dash.Cooldown'))
            ..' forbid='..tostring(has(c,'CharacterState.AbilityState.Dash.Forbid')))
        return accepted
    end
    local function scheduleDodge(c,action)
        if s.nativeDodgeQueued or not s:retains(c)or inDodge(c)then return end
        local request={scope=c.scope,at=c.now,input=N.ref(action)};s.nativeDodgeQueued=request
        s.manualRequest={scope=c.scope,at=c.now}
        ExecuteInGameThread(function()
            if s.nativeDodgeQueued~=request then return end
            s.nativeDodgeQueued=nil
            local current=N.context()
            local resolved=N.resolve(request.input)
            if current and resolved and current.scope==request.scope and current.now>=request.at
                and current.now-request.at<=.12 then
                local ok,why=pcall(s.requestDodge,s,current,resolved)
                if not ok then
                    N.log('STANCE native dodge request failed: '..tostring(why));s.dodgePending=nil;s.nextResume=current.now+.10
                    local restored,reason=pcall(s.restoreGuard,s,current)
                    if not restored then N.log('STANCE guard handoff restore failed: '..tostring(reason))end
                end
            else s.manualRequest=nil end
        end)
    end
    local function input(c,path)
        if not s:trackScope(c)then return end
        if path==B then
            local _,stamp=fresh(c,B)
            if stamp then trace('B_fresh','stamp='..tostring(stamp));scheduleToggle(c,stamp)end
        elseif path==DODGE then
            local action=fresh(c,DODGE)
            if action then scheduleDodge(c,action)end
        elseif path~=nil and path~=B_HOLD and path~=DEFLECT_INPUT and path~=STANCE_INPUT and(core.locked or s.holdDodge)then
            s:unlock('other_action_input',true,false)
            s.holdDodge=nil;s.nextResume=nil
            if s.guardHandoff then s.guardHandoff.notBefore=c.now+.12 end
        end
    end
    function s:dodgeStarted(a)
        local c=N.context()
        if not self:retains(c)or not owns(c,a)then return end
        self.dodgeStartReports=(self.dodgeStartReports or 0)+1
        if self.dodgeStartReports<=12 then N.log('MANUAL SIDESTEP dodge activation observed class='..tostring(class(a)))end
        if not self.nativeDodge or not self.nativeDodge:isOrdinary(a)then self:unlock('other_dodge_action',true,false);return end
        self.dodgeAction=N.ref(a);self.dodgeActivation=a.ActivationCount;self.dodgePending=nil;self.nextResume=nil
        self.returnToLoop={scope=c.scope,ability=N.ref(a),activation=a.ActivationCount}
        self.returnQueued=nil
    end
    function s:dodgeEnded(a,activation)
        local c=N.context();local r=self.returnToLoop
        if not c or c.scope~=self.scope or not r or r.scope~=c.scope
            or not N.sameRef(r.ability,a)or r.activation~=activation or a.ActivationCount~=activation
            or not N.sameRef(self.dodgeAction,a)or self.dodgeActivation~=activation or self.returnQueued then return end
        self.nextResume=c.now;self.returnQueued=r
        -- Run after the native end graph has cleaned its invulnerability and
        -- montage ownership. Never cancel an active dodge to restore stance.
        ExecuteInGameThread(function()
            if s.returnQueued~=r then return end
            s.returnQueued=nil
            local current=N.context();local ability=N.resolve(r.ability)
            if s.returnToLoop~=r or not current or current.scope~=r.scope
                or not ability or ability.ActivationCount~=r.activation then return end
            local ok,why=pcall(s.update,s,current)
            if not ok then log('dodge return failed: '..tostring(why))end
        end)
    end
    local function guard(context,down)
        local c=N.context();local a=N.object(context)
        if not owns(c,a)or not s:trackScope(c)then return end
        s.passive=N.ref(a)
        if s.syntheticGuard then return end
        if down and a['Stance Key Down']==true and has(c,'CharacterState.AbilityState.Stance.HoldingStanceKey')then
            s.guardHandoff=nil
        end
        local changed=s.rawGuard~=down;s.rawGuard=down;core:setLB(down)
        if not down then
            s.guardHandoff=nil
            if not core.locked then s.holdDodge=nil;s.nextResume=nil;s.returnToLoop=nil;s.returnQueued=nil end
        end
        if changed then trace('native_guard_event',tostring(down))end
        if onGuard and changed then onGuard(c,down)end
    end
    local function parryOpen(c)
        local a=N.resolve(s.passive)
        local untilTime=a and a['Perfect Window']
        return finite(untilTime)and c.now<untilTime
    end
    local function gate(context)
        local c=N.context();local a=N.object(context)
        if not core.locked or not s:retains(c)or not owns(c,a)then return end
        if not parryOpen(c)or inDodge(c)then return false end
        -- Returning nil preserves native checks and result; never force Perfect.
    end
    local function hook(path,callback,native)
        if s.hooks[path]then return true end
        local f=N.find(path);if not f or((f:GetFunctionFlags()&0x400)~=0)~=(native==true)then return false end
        local safe=function(...)
            local ok,value=pcall(callback,...)
            if ok then return value end
            if s.error~=tostring(value)then s.error=tostring(value);N.log('STANCE input hook failed: '..s.error)end
        end
        if native then RegisterHook(path,safe,function()end)else RegisterHook(path,safe)end
        s.callbacks[#s.callbacks+1]=safe;s.hooks[path]=true;return true
    end
    function s:install()
        local down=hook(DEFLECT..'On Stance Key Down',function(context)guard(context,true)end)
        local up=hook(DEFLECT..'On Stance Key Release',function(context)guard(context,false)end)
        local give=hook(DEFLECT..'Give Perfect Window',function(context)
            local c=N.context();local a=N.object(context)
            if owns(c,a)and s:trackScope(c)then s.passive=N.ref(a)end
        end)
        local begin=hook(STANCE..'K2_ActivateAbility',function(context)
            local a=N.object(context);local c=N.context()
            if class(a)~=SWORD or not owns(c,a)or not s:trackScope(c)then return end
            s.stance=N.ref(a)
            s.returnToLoop=nil;s.returnQueued=nil
            trace('native_stance_started','activation='..tostring(a.ActivationCount))
            if s.holdDodge and not inDodge(c)then s.holdDodge=nil end
            if core.locked then a['Stance Key Down']=true end
        end)
        local ended=hook(STANCE..'K2_OnEndAbility',function(context)
            local a=N.object(context);local c=N.context()
            if not c or c.scope~=s.scope or not N.sameRef(s.stance,a)then return end
            s.stance=nil
            trace('native_stance_ended','locked='..tostring(core.locked))
            if core.locked or s.holdDodge and s.rawGuard then s.nextResume=c.now+.10 end
        end)
        local release=hook(STANCE..'On Stance Key Up',function(context)
            local c=N.context();local a=N.object(context)
            if core.locked and s:retains(c)and N.sameRef(s.stance,a)and not inDodge(c)then a['Stance Key Down']=true end
        end)
        local loopReturn=hook(STANCE..'Play Stance Enter on Activate',function(context)
            local r=s.returnToLoop;if not r then return end
            local c=N.context();local a=N.object(context)
            if not c or c.scope~=s.scope or c.scope~=r.scope or class(a)~=SWORD or not owns(c,a)
                or not c.alive or not N.softSword(c)or not(core.locked or s.holdDodge and s.rawGuard)
                or inDodge(c)or gameBlocked(c)or not has(c,'CharacterState.Space.Ground')or selectionBlocked(c)then return end
            trace('dodge_return_loop','skip repeated stance enter')
            return false
        end)
        local stanceGate=hook(SWORD..':K2_CanActivateAbility',function(context,rawInfo)
            local r=s.returnToLoop;if not r then return end
            local c=N.context();local a=N.object(context);local info=N.unwrap(rawInfo)
            if class(a)==SWORD and c and c.scope==s.scope and c.scope==r.scope
                and(same(info and N.object(info.AvatarActor),c.pawn)or owns(c,a))and inDodge(c)then return false end
        end)
        local passiveGate=hook(DEFLECT..'Can Activate Ability On Frame',function(context)
            local c=N.context();local a=N.object(context)
            if owns(c,a)and s:retains(c)then s.passive=N.ref(a);return gate(context)end
        end)
        local activeGate=hook(STANCE..'Try Get Result Data',function(context)
            if N.sameRef(s.stance,N.object(context))then return gate(context)end
        end)
        local dodgeGate=hook('/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:K2_CanActivateAbility',function(context,rawInfo)
            local a=N.object(context)
            if class(a)~=NATIVE_STANCE_DODGE then return end
            local c=N.context();local info=N.unwrap(rawInfo)
            if not c or not(same(info and N.object(info.AvatarActor),c.pawn)or owns(c,a))
                or not s:trackScope(c)or not s:retains(c)or gameBlocked(c)
                or s.selectionBusy and s.selectionBusy(c)then return end
            if inDodge(c)or s.nativeDodgeQueued then return false end
            if not s.nativeDodge or not s.nativeDodge.ready then return end
            local action=fresh(c,DODGE)
            if action then
                scheduleDodge(c,action)
                if s.nativeDodgeQueued then return false end
            end
        end)
        local flower=hook(ACTION..'K2_CanActivateAbility',function(context)
            local a=N.object(context);if class(a)~=FLOWER then return end
            local c=N.context();if not owns(c,a)or not s:trackScope(c)then return end
            snapshot(c,'flower_eligibility_hook')
            if gameBlocked(c)or selectionBlocked(c)then return end
            if s.claim and s.claim.scope==c.scope and c.now-s.claim.stamp<=.2 then return false end
            if s:canToggle(c)then
                local _,stamp=fresh(c,B)
                if stamp and scheduleToggle(c,stamp)then return false end
            end
        end)
        local inputHooks=true
        for _,name in ipairs({'TryActivateAbilitiesByTagAndInput','TryActivateAbilityByClassAndInput',
            'TryActivateAbilityByTagAndInput','TryActivateAbilityByClassAndInputWithEvent'})do
            local ok=hook(INPUT_UTILS..name,function(_,asc,rawInput)
                local c=N.context()
                if c and same(N.object(asc),c.asc)then
                    local path=N.path(N.object(rawInput))
                    if path==B or path==DEFLECT_INPUT or path==STANCE_INPUT then trace('native_input_dispatch',path)end
                    input(c,path)
                end
            end,true)
            if name=='TryActivateAbilitiesByTagAndInput'then inputHooks=ok end
        end
        hook(LOADED,function()s:clearScope('loading_screen_ended')end)
        self.ready=down and up and give and begin and ended and release and loopReturn and stanceGate
            and passiveGate and activeGate and dodgeGate and flower and inputHooks
        self.breakHookReady=self.ready;self.dodgeHooksReady=self.ready
        if self.ready and not self.announced then
            self.announced=true
            N.log('MANUAL SIDESTEP stance input hooks ready B=toggle guard=tap dodge=native alternating')
        end
        return self.ready
    end
    function s:watchDodge()return self.ready==true end
    function s:pollDodge(c)
        c=c or N.context();if not self:trackScope(c)or not self.ready then return end
        local ok,why=pcall(observePhysical,c)
        if not ok and self.traceObserverError~=tostring(why)then
            self.traceObserverError=tostring(why);trace('observer_failed',self.traceObserverError)
        end
        input(c,B)
        if self:retains(c)then input(c,DODGE)end
    end
    function s:update(c)
        if not self:trackScope(c)or not self.ready then return end
        if self.nativeDodge then self.nativeDodge:update(c)end
        if self.guardHandoff and not inDodge(c)and not selectionBlocked(c)then self:restoreGuard(c)end
        if not core.locked and not(self.holdDodge and self.rawGuard)then
            self.returnToLoop=nil;self.returnQueued=nil;return
        end
        if not N.softSword(c)then self:unlock('weapon_changed',true,false);self.holdDodge=nil;return end
        local game=N.find('/Script/Engine.Default__GameplayStatics')
        if not game or game:IsGamePaused(c.pawn)then return end
        if has(c,'CharacterState.Native.Sequence')or has(c,'CharacterState.AbilityState.InSpecialPerform')
            or has(c,'CharacterState.Stand.Break')or has(c,'CharacterState.Hitreact.Phase.Act')
            or has(c,'CharacterState.Hitreact.Phase.Combo')then
            self:unlock('other_action_or_perform',true,false);self.holdDodge=nil;return
        end
        if c.pc:IsMoveInputIgnored()then return end
        if selectionBlocked(c)then return end
        if inDodge(c)then return end
        if self.dodgeAction then self.dodgeAction=nil;self.nextResume=c.now end
        if self.dodgePending then self.dodgePending=nil;self.nextResume=c.now+.10 end
        if not core.locked then
            local driver=c.pawn:GetLocomotionDriverComponent()
            if N.valid(driver)then
                local v=driver:GetCurrentMoveInputRaw()
                if v.X*v.X+v.Y*v.Y>.18*.18 then self.holdDodge=nil;return end
            end
        end
        local a=activeStance()
        local info=c.asc.LocalAnimMontageInfo;local current=info and N.object(info.AnimatingAbility)
        if owns(c,current)and current.bIsActive and not same(current,a)then
            local hold=N.find(HOLD_DEFLECT)
            if N.valid(hold)and current:IsA(hold)then return end
            self:unlock('other_native_action',true,false);self.holdDodge=nil;return
        end
        if self.guardHandoff then self:restoreGuard(c);a=activeStance()end
        if a then
            if core.locked then a['Stance Key Down']=true end
            self.holdDodge=nil;self.resumeAttempts=0;return
        end
        if not self.nextResume then self.nextResume=c.now+.10 end
        if c.now<self.nextResume or not has(c,'CharacterState.Space.Ground')then return end
        if (self.resumeAttempts or 0)>=5 then self:unlock('stance_resume_rejected',false);self.holdDodge=nil;return end
        self.resumeAttempts=(self.resumeAttempts or 0)+1;self.nextResume=c.now+.20
        local cls=N.find(SWORD)or LoadAsset(SWORD)
        if N.valid(cls)then
            local accepted=c.asc:TryActivateAbilityByClass(cls,false)
            trace('stance_activate_return','accepted='..tostring(accepted)..' attempt='..self.resumeAttempts)
        else trace('stance_class_unavailable',SWORD)end
    end
    return s
end
return M
