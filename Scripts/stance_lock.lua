local M={}
local DEFLECT='/PBZDeflectSystem/Abilities/BP_PlayerDeflectPassive.BP_PlayerDeflectPassive_C:'
local STANCE='/PBZDeflectSystem/Abilities/BP_StanceAction_Base_Player.BP_StanceAction_Base_Player_C:'
local SWORD_STANCE='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
local BREAK_ESCAPE='/PBZCombatAsset/ActorData/Players/Hun/Abilities/BreakEscape/GA_Hun_BreakEscape.GA_Hun_BreakEscape_C:K2_ActivateAbility'
local CROUCH='/SGameLocomotionDriver/Input/IA_Crouch.IA_Crouch'
local DODGE='/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge'
local DASH_TAG='Ability.Action.Hun.Dash'
local INPUT_COMPONENT='/Script/SGameInputSystem.AbilityInputComponent'
local INPUT_UTILS='/Script/SGameInputSystem.AbilityInputUtils:'
local HOLD_DEFLECT='/PBZCombatAsset/Prototypes/Abilities/Base/BP_HoldDeflect_Base.BP_HoldDeflect_Base_C'
local DODGE_PRIORITY=-1
local DODGE_PRESS_MAX_AGE=.12
local DODGE_START_GRACE=.12
local LOADED='/Game/PBZContent/Blueprint/BP_GameInstance.BP_GameInstance_C:EndPBZLoadingScreen'
local RESUME_DELAY=.10
local RESTART_GRACE=1
local RECOVERY_ATTEMPTS=5
local RECOVERY_RETRY_DELAY=.20

function M.new(N,core,onGuard)
    local s={hooks={},callbacks={},rawGuard=false,lockId=0}
    local function trace(event,reason,detail)
        local message=('STANCE %s id=%d reason=%s physical_guard=%s game_time=%s'):format(
            event,s.lockId,reason,tostring(s.rawGuard),tostring(s.lastTime))
        if detail~=nil then message=message..' detail='..tostring(detail):gsub('[\r\n]+',' ') end
        N.log(message)
    end
    core.onStanceChanged=function(locked,reason,detail)
        if locked then s.lockId=s.lockId+1 end
        if reason=='crouch_pressed' then
            detail=('last_triggered=%s elapsed=%s trigger_event=%s'):format(
                tostring(s.lastCrouch),tostring(s.crouchElapsed),tostring(s.crouchEvent))
        end
        trace(locked and 'LOCK' or 'EXIT',reason,detail)
        s.resumeWait=nil
    end
    local function waitFor(reason,detail)
        if s.resumeWait==reason then return end
        s.resumeWait=reason
        trace('WAIT',reason,detail)
    end
    local function same(first,second)
        return N.valid(first) and N.valid(second) and first:GetAddress()==second:GetAddress()
            and N.path(first)==N.path(second)
    end
    local function tag(c,name)
        return c.asc:GetGameplayTagCount({TagName=FName(name)})>0
    end
    local function owns(c,ability)
        return c and N.valid(ability) and same(ability:GetAvatarActorFromActorInfo(),c.pawn)
    end
    local function active(ref)
        local ability=N.resolve(ref)
        return ability and ability.bIsActive and ability or nil
    end
    local function activeStance()
        return active(s.stance)
    end
    local function nativeDodge(c)
        local dodge=active(s.dodgeAction)
        if dodge and dodge.ActivationCount==s.dodgeActivation and owns(c,dodge) then return dodge end
    end
    local function dodgeInProgress(c)
        local pending=s.dodgePending
        if pending and pending.scope==c.scope and c.now>=pending.started and c.now<=pending.untilTime then return true end
        return nativeDodge(c)~=nil
    end
    local function startRecovery(c,reason)
        s.lastResume=nil
        s.earlyEnd=false
        s.nextResume=c.now+RESUME_DELAY
        s.recovery={reason=reason,remaining=RECOVERY_ATTEMPTS}
        trace('RETAIN',reason)
    end

    local function postponeRecovery(c,reason)
        local recovery=s.recovery
        if recovery.remaining>0 then
            s.nextResume=c.now+RECOVERY_RETRY_DELAY
            s.earlyEnd=false
            trace('RESUME_RETRY',reason,
                ('after=%s remaining=%d'):format(recovery.reason,recovery.remaining))
        else
            s.nextResume=nil
            waitFor('recovery_attempts_exhausted',recovery.reason)
        end
    end

    function s:unlock(reason,release,playExit,detail)
        if not core.locked then return end
        core:interruptStance(reason,detail)
        self.nextResume=nil
        self.lastResume=nil
        self.earlyEnd=false
        self.suspended=false
        self.breakSuspended=false
        self.breakAction=nil
        self.dodgeAction=nil
        self.dodgePending=nil
        self.recovery=nil
        local ability=activeStance()
        if release and ability then
            ability['Stance Key Down']=false
            if playExit and N.valid(ability) and ability.bIsActive then
                ability['Go To Stance Or End'](ability,false,true)
            end
        end
    end

    function s:clearScope(reason,samePlayer,detail)
        local release=samePlayer and not self.rawGuard
        local ok,why=pcall(self.unlock,self,reason,release,false,detail)
        self.scope=nil
        self.world=nil
        self.rawGuard=false
        self.guardPressedAt=nil
        core:resetStanceInput() -- a lifecycle reset must not count as a physical release
        self.stance=nil
        self.breakSuspended=false
        self.breakAction=nil
        self.dodgeAction=nil
        self.dodgePending=nil
        self.recovery=nil
        self.lastCrouch=nil
        self.crouchBaseline=false
        self.lastDodgePress=nil
        self.nativeDodgeTime=nil
        self.lastTime=nil
        if not ok then N.log('STANCE lifecycle release failed: '..tostring(why)) end
    end

    function s:trackScope(c,contextError)
        local reason,detail
        if not c then
            reason=contextError and 'context_error' or 'context_unavailable'
            detail=contextError
        elseif not c.alive then
            reason='player_dead'
        elseif c.scope~=s.scope then
            reason=s.world and N.valid(c.world) and not N.sameRef(s.world,c.world) and 'world_changed' or 'player_scope_changed'
            detail=core.locked and ('previous=%s current=%s'):format(tostring(s.scope),tostring(c.scope))
        elseif s.lastTime and c.now<s.lastTime then
            reason='world_time_reset'
            detail='new_game_time='..c.now
        end
        if reason then
            s:clearScope(reason,c and c.alive and c.scope==s.scope,detail or nil)
            if c and c.alive then
                s.scope=c.scope
                s.world=N.ref(c.world)
            end
        end
        if c and c.alive then s.lastTime=c.now end
        return s.scope~=nil
    end

    local function guardEvent(context,held)
        local c=N.context()
        local ability=N.object(context)
        if not owns(c,ability) or not s:trackScope(c) then return end
        local changed=s.rawGuard~=held
        s.rawGuard=held
        if changed then s.guardPressedAt=held and c.now or nil end
        if onGuard and changed then onGuard(c,held) end
        core:setLB(held)
        if changed and held and s.ready and not core.locked and activeStance() then
            core:updateStanceLock(c.now,true)
        end
        if changed and core.locked then trace('INPUT',held and 'guard_pressed' or 'guard_released') end
        if not held and core.locked and (not s.recovery or s.recovery.remaining>0) then
            s.nextResume=c.now+RESUME_DELAY
        end
    end
    local function stanceEvent(context,ended,cancelled)
        local ability=N.object(context)
        if not N.valid(ability) or N.path(ability:GetClass())~=SWORD_STANCE then return end
        local c=N.context()
        if not owns(c,ability) or not s:trackScope(c) then return end
        if ended then
            if not N.sameRef(s.stance,ability) then return end
            s.stance=nil
            core:updateStanceLock(c.now,false)
            if core.locked then
                s.earlyEnd=s.lastResume~=nil and c.now-s.lastResume<RESTART_GRACE
                s.nextResume=c.now+RESUME_DELAY
                trace('NATIVE_END','stance_ability_ended',('cancelled=%s activation=%s early_after_resume=%s'):format(
                    tostring(N.unwrap(cancelled)),tostring(ability.ActivationCount),tostring(s.earlyEnd)))
            end
        else
            s.stance=N.ref(ability)
            core:updateStanceLock(c.now,false)
            if s.ready and not core.locked then core:updateStanceLock(c.now,true) end
            if core.locked then trace('NATIVE_START','stance_ability_started',ability.ActivationCount) end
        end
    end
    local function releaseEvent(context)
        if not core.locked then return end
        local ability=N.object(context)
        local c=N.context()
        if not owns(c,ability) or not s:trackScope(c) or not core.locked or not N.sameRef(s.stance,ability) then return end
        if s.breakSuspended or dodgeInProgress(c) or tag(c,'CharacterState.Stand.Break')
            or tag(c,'CharacterState.AbilityState.InSpecialPerform') then return end
        if ability.bIsActive then ability['Stance Key Down']=true end
    end
    local function suspendForBreak(ability)
        if s.breakSuspended then return end
        s.breakSuspended=true
        s.nextResume=nil
        s.recovery=nil
        s.resumeWait=nil
        s.crouchBaseline=false
        if ability then ability['Stance Key Down']=false end
        trace('SUSPEND','guard_break')
    end
    local function breakActionStarted(context)
        if not core.locked then return end
        local ability=N.object(context)
        local c=N.context()
        if not owns(c,ability) or not s:trackScope(c) or not core.locked or not N.softSword(c) then return end
        suspendForBreak(nil)
        s.breakAction=N.ref(ability)
        trace('NATIVE_START','break_escape_started',ability.ActivationCount)
    end
    function s:dodgeStarted(ability)
        if not core.locked and not self.rawGuard and not self.stance and not self.dodgePending then return end
        local c=N.context()
        if not owns(c,ability) or not self:trackScope(c) or not N.softSword(c) then return end
        local first=not self.dodgeAction
        self.dodgeAction=N.ref(ability)
        self.dodgeActivation=ability.ActivationCount
        self.nextResume=nil
        if first then trace('SUSPEND','dodge_started',N.path(ability:GetClass())) end
    end
    local prioritizeDodge,defenseYields
    local function hook(path,callback)
        if s.hooks[path] then return true end
        local func=N.find(path)
        if not func or (func:GetFunctionFlags()&0x400)~=0 then return false end
        local safe=function(...)
            local ok,result=pcall(callback,...)
            if ok then return result end
            if s.hookError~=tostring(result) then
                s.hookError=tostring(result)
                N.log('STANCE hook failed: '..s.hookError)
            end
        end
        RegisterHook(path,safe)
        s.hooks[path]=true
        s.callbacks[#s.callbacks+1]=safe
        return true
    end
    function s:install()
        local down=hook(DEFLECT..'On Stance Key Down',function(context)guardEvent(context,true)end)
        local up=hook(DEFLECT..'On Stance Key Release',function(context)guardEvent(context,false)end)
        local begin=hook(STANCE..'K2_ActivateAbility',function(context)stanceEvent(context,false)end)
        local ended=hook(STANCE..'K2_OnEndAbility',function(context,cancelled)stanceEvent(context,true,cancelled)end)
        local release=hook(STANCE..'On Stance Key Up',releaseEvent)
        local loaded=hook(LOADED,function()
            local c=N.context()
            s:clearScope('loading_screen_ended',c and c.alive and c.scope==s.scope)
        end)
        self.breakHookReady=hook(BREAK_ESCAPE,breakActionStarted)
        if self.breakHookReady and not self.breakHookAnnounced then
            self.breakHookAnnounced=true
            N.log('STANCE break recovery hook ready: GA_Hun_BreakEscape')
        end
        self.ready=down and up and begin and ended and release and loaded
        if self.ready and not self.announced then
            self.announced=true
            N.log('STANCE hooks ready: guard press/release and local stance lifecycle')
        end
        local passiveGate=hook(DEFLECT..'Can Activate Ability On Frame',function(context)
            if defenseYields(context) then return false end
        end)
        local activeGate=hook(STANCE..'Try Get Result Data',function(context)
            if N.sameRef(s.stance,N.object(context)) and defenseYields(context) then return false end
        end)
        -- This override sits on the specific weapon Blueprint, after its parent
        -- may have applied the transient enter-to-loop effect. Strip that effect
        -- only on a guarded rejection while the stance is already inactive.
        local entryGate=hook(SWORD_STANCE..':K2_CanActivateAbility',function(_,actorInfo)
            if not s:watchDodge() or activeStance() then return end
            local c=N.context()
            if not c or not c.alive or c.scope~=s.scope or not dodgeInProgress(c) then return end
            local info=N.unwrap(actorInfo)
            if not info or not same(N.object(info.AvatarActor),c.pawn) then return end
            local effect=N.find('/PBZCombatAsset/Prototypes/GameplayEffects/GE_EnterStanceToLoop.GE_EnterStanceToLoop_C')
            if effect then c.asc:RemoveActiveGameplayEffectBySourceEffect(effect,nil,-1) end
            return false
        end)
        for _,name in ipairs({'TryActivateAbilitiesByTagAndInput','TryActivateAbilityByClassAndInput','TryActivateAbilityByTagAndInput'}) do
            local path=INPUT_UTILS..name
            if not self.hooks[path] then
                local func=N.find(path)
                if func and (func:GetFunctionFlags()&0x400)~=0 then
                    local callback=function(_,asc,rawInput)
                        if not s:watchDodge() or s.dodgePending or N.path(N.object(rawInput))~=DODGE then return end
                        local c=N.context()
                        if c and same(N.object(asc),c.asc) then
                            -- Keep cancellation outside native activation's
                            -- ability list and the current Blueprint stack.
                            s.nativeDodgeTime=c.now
                        end
                    end
                    local function safe(...)
                        local ok,why=pcall(callback,...)
                        if not ok then trace('DODGE_PRIORITY','input_hook_error',why) end
                    end
                    RegisterHook(path,safe,function()end)
                    self.hooks[path]=true
                    self.callbacks[#self.callbacks+1]=safe
                end
            end
        end
        self.dodgeHooksReady=passiveGate and activeGate and entryGate
        if self.dodgeHooksReady and not self.dodgeHooksAnnounced then
            self.dodgeHooksAnnounced=true
            N.log('STANCE dodge cancel hooks ready: passive, active guard and restart gates')
        end
        return self.ready
    end

    function s:watchDodge()
        return self.ready and self.dodgeHooksReady and self.scope
            and (core.locked or self.rawGuard or self.stance or self.dodgePending or self.dodgeAction)
    end

    local function freshDodgeInput(c)
        local action=N.resolve(s.dodgeInput)
        if not action then
            action=N.find(DODGE)
            if not N.valid(action) then return end
            s.dodgeInput=N.ref(action)
        end
        local input=c.pc.PlayerInput
        if not N.valid(input) then return end
        local actions=input.ActionInstanceData
        if not actions:Contains(action) then return end
        local instance=N.unwrap(actions:Find(action))
        local stamp=instance.LastTriggeredWorldTime
        if type(stamp)~='number' or stamp<=0 or stamp==s.lastDodgePress then return end
        local age=c.now-stamp
        if age<0 or age>DODGE_PRESS_MAX_AGE then return end
        return action,stamp
    end
    local function canYield(c)
        return c and c.alive and c.scope==s.scope and not s.breakSuspended
            and N.softSword(c) and tag(c,'CharacterState.Space.Ground')
            and not tag(c,'CharacterState.Stand.Break') and not tag(c,'CharacterState.AbilityState.InSpecialPerform')
    end
    local function defenseAction(c)
        local stance=activeStance()
        local montage=c.asc.LocalAnimMontageInfo
        local current=montage and N.object(montage.AnimatingAbility)
        if owns(c,current) and current.bIsActive and not same(current,stance) then
            if not s.holdDeflectClass then s.holdDeflectClass=N.find(HOLD_DEFLECT) end
            if not s.holdDeflectClass or not current:IsA(s.holdDeflectClass) then return end
            return current,stance
        end
        if owns(c,stance) then return stance end
    end
    defenseYields=function(context)
        if not s:watchDodge() then return end
        local c=N.context()
        if not owns(c,N.object(context)) or not canYield(c) then return end
        if s.autoDefense and s.autoDefense:shouldYield(c)then
            s.autoDefense:guardYielded(c);return true
        end
        return dodgeInProgress(c) or defenseAction(c) and freshDodgeInput(c)~=nil
    end
    prioritizeDodge=function(c)
        if not canYield(c) or s.dodgePending then return end
        local action,stamp=freshDodgeInput(c)
        if not action then return end
        s.lastDodgePress=stamp
        local started=nativeDodge(c)
        local guard,stance
        if started then
            guard=activeStance()
            if not owns(c,guard) then return end
        else
            guard,stance=defenseAction(c)
        end
        if not guard then return end
        local component
        if not started then
            local inputClass=N.find(INPUT_COMPONENT)
            if not inputClass then return end
            component=c.pawn:GetComponentByClass(inputClass)
            if not N.valid(component) or not same(N.object(component.AbilitySystem),c.asc) then return end
        end
        local request={scope=c.scope,started=c.now,untilTime=c.now+DODGE_START_GRACE}
        s.dodgePending=request
        local guardPath=N.path(guard:GetClass())
        local cancelled,accepted=false,false
        local outcome,why=pcall(function()
            cancelled=N.forceCancelAction(c,guard)
            if not cancelled then return end
            if stance and stance.bIsActive and not N.forceCancelAction(c,stance) then return end
            if nativeDodge(c) then accepted=true;return end
            -- Native Dodge After Deflect uses the same Force entry point and
            -- carries the real IA_Dodge. GAS still owns the dodge ability.
            accepted=component:ForceActivateExternalActionAbilityByTag({TagName=FName(DASH_TAG)},action,DODGE_PRIORITY)==true
        end)
        if not outcome or not accepted then
            if s.dodgePending==request then s.dodgePending=nil end
            if cancelled and core.locked and not activeStance() then startRecovery(c,'dodge_request_rejected') end
        elseif core.locked and not nativeDodge(c) then
            startRecovery(c,'dodge_request_accepted')
        end
        trace('DODGE_PRIORITY','manual_dodge',('guard=%s cancelled=%s accepted=%s native_input=%s detail=%s'):format(
            tostring(guardPath),tostring(cancelled),tostring(accepted),tostring(s.nativeDodgeTime==c.now),tostring(why)))
    end
    function s:pollDodge(c)
        if not self:watchDodge() then return end
        c=c or N.context()
        if not c or not c.alive or c.scope~=self.scope then return end
        if self.dodgePending and c.now>self.dodgePending.untilTime then self.dodgePending=nil end
        local game=N.find('/Script/Engine.Default__GameplayStatics')
        if game and not game:IsGamePaused(c.pawn) then prioritizeDodge(c) end
        if not core.locked and not self.rawGuard and not dodgeInProgress(c) then self.dodgeAction=nil end
    end

    local function crouchPressed(c)
        local action=N.resolve(s.crouch)
        if not action then
            action=N.find(CROUCH)
            if not N.valid(action) then return false end
            s.crouch=N.ref(action)
        end
        local input=c.pc.PlayerInput
        if not N.valid(input) then return false end
        local actions=input.ActionInstanceData
        if not actions:Contains(action) then return false end
        local instance=N.unwrap(actions:Find(action))
        local stamp=instance.LastTriggeredWorldTime
        if type(stamp)~='number' then return false end
        local event=instance.TriggerEvent
        local triggered=type(event)=='number' and (event&1)~=0
        if not s.crouchBaseline then
            s.crouchBaseline=true
            s.lastCrouch=stamp
            s.crouchElapsed=instance.ElapsedTriggeredTime
            s.crouchActive=triggered
            return false
        end
        local wasTriggered=s.crouchActive
        s.crouchActive=triggered
        if stamp==s.lastCrouch then return false end
        local elapsed=instance.ElapsedTriggeredTime
        local fresh=not wasTriggered or type(elapsed)=='number'
            and (type(s.crouchElapsed)~='number' or elapsed<=s.crouchElapsed)
        s.lastCrouch=stamp
        s.crouchElapsed=elapsed
        s.crouchEvent=event
        return fresh
    end

    function s:update(c,contextError,danceActive)
        if not self:trackScope(c,contextError) or not self.ready then return end
        if not self.rawGuard and not core.locked then
            self.crouchBaseline=false
            return
        end
        if tag(c,'CharacterState.Stand.Break') then
            if core.locked then suspendForBreak(activeStance()) end
            core:updateStanceLock(c.now,false)
            self.crouchBaseline=false
            return
        end
        if tag(c,'CharacterState.AbilityState.InSpecialPerform') then
            if core.locked and not self.suspended then trace('SUSPEND','execution_started') end
            self.suspended=core.locked
            core:updateStanceLock(c.now,false)
            self.crouchBaseline=false
            return
        end
        if not N.softSword(c) then
            self:unlock('soft_sword_tag_missing',true)
            core:updateStanceLock(c.now,false)
            self.crouchBaseline=false
            return
        end
        if self.breakSuspended then
            local action=N.resolve(self.breakAction)
            if action and action.bIsActive then
                waitFor('break_escape_active')
                return
            end
            self.breakAction=nil
            self.breakSuspended=false
            startRecovery(c,'guard_break_recovered')
        end
        if self.suspended then
            self.suspended=false
            self.earlyEnd=false
            self.nextResume=c.now+RESUME_DELAY
            trace('RETAIN','execution_ended')
        end
        local game=N.find('/Script/Engine.Default__GameplayStatics')
        if not game or game:IsGamePaused(c.pawn) then
            if core.locked then waitFor(game and 'game_paused' or 'game_state_unavailable') end
            self.crouchBaseline=false
            return
        end
        if not core.locked then
            if not core:updateStanceLock(c.now,activeStance()~=nil) then return end
            self.crouchBaseline=false
            crouchPressed(c)
        elseif crouchPressed(c) then
            self:unlock('crouch_pressed',not self.rawGuard,true)
            local movement=c.pawn.CharacterMovement
            if N.valid(movement) and movement.bWantsToCrouch then
                movement.bWantsToCrouch=false
            end
        end
        if not core.locked then return end
        if danceActive then
            waitFor('sword_dance_active')
            return
        end
        if dodgeInProgress(c) then
            waitFor('dodge_active')
            return
        end
        self.dodgePending=nil
        if self.dodgeAction then
            self.dodgeAction=nil
            startRecovery(c,'dodge_ended')
        end
        local ability=activeStance()
        if ability then
            if self.recovery and (not self.lastResume or c.now-self.lastResume>=RESTART_GRACE) then
                self.recovery=nil
            end
            if self.resumeWait then
                trace('RETAIN','native_stance_active',self.resumeWait)
                self.resumeWait=nil
            end
            if ability['Stance Key Down']~=true then ability['Stance Key Down']=true end
            return
        end
        if not self.nextResume then
            if not self.recovery or self.recovery.remaining>0 then waitFor('no_resume_scheduled') end
            return
        end
        if c.now<self.nextResume then return end
        if not tag(c,'CharacterState.Space.Ground') then waitFor('not_grounded');return end
        local montage=c.asc.LocalAnimMontageInfo
        local current=montage and N.object(montage.AnimatingAbility)
        if owns(c,current) and current.bIsActive then
            self.earlyEnd=false
            waitFor('another_action_active',N.path(current))
            return
        end
        if tag(c,'CharacterState.Hitreact.Phase.Act') or tag(c,'CharacterState.Hitreact.Phase.Combo') then
            self.earlyEnd=false
            waitFor('hit_reaction_active')
            return
        end
        if self.earlyEnd then
            if self.recovery then
                postponeRecovery(c,'native_stance_ended_early')
            else
                self:unlock('native_stance_ended_early',false, false, 'grace_seconds='..RESTART_GRACE)
            end
            return
        end
        self.nextResume=nil
        local stanceClass=N.find(SWORD_STANCE)
        self.lastResume=c.now
        if not stanceClass then
            self:unlock('native_stance_class_missing',false)
            return
        end
        if self.recovery then self.recovery.remaining=self.recovery.remaining-1 end
        trace('RESUME_ATTEMPT','try_activate_stance',self.recovery and self.recovery.reason or self.resumeWait)
        self.resumeWait=nil
        if c.asc:TryActivateAbilityByClass(stanceClass,false) then
            trace('RESUME_ACCEPTED','try_activate_stance')
        elseif self.recovery then
            postponeRecovery(c,'native_resume_rejected')
        else
            self:unlock('native_resume_rejected',false)
        end
    end
    return s
end
return M
