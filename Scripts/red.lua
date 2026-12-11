local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/'
local function move(name)
    local asset='GA_Hun_SlitheringSword_'..name
    return ROOT..asset..'.'..asset..'_C'
end
local FLOWER=move('DA')
local DANCE=move('Potential')
local ATTACK_ROOT='/PBZCombatAsset/Prototypes/Abilities/Base/'
local HEAVY=ATTACK_ROOT..'BP_HeavyAttack_Base.BP_HeavyAttack_Base_C'
local AIR=ATTACK_ROOT..'BP_HeavyAttack_Air_Base.BP_HeavyAttack_Air_Base_C'
local ACTION='/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C'
local EXEC='/SGameExecution/GA/GA_ExecutionAbilityBase.GA_ExecutionAbilityBase_C'
local SHACHI_EXEC=ATTACK_ROOT..'PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C'
local SIMPLE_BASE=ATTACK_ROOT..'GA_SimpleExecution_Base.GA_SimpleExecution_Base_C'
local SIMPLE='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/ExE/GA_SimpleExecution_SlitheringSword.GA_SimpleExecution_SlitheringSword_C'
local SIMPLE_TIMELINES={SlitheringSwordSingle_1=true,SlitheringSwordSingle_2=true,
    SlitheringSwordMulti_1=true,SlitheringSwordMulti_2=true,SlitheringSwordFrontBack_1=true,SlitheringSword360_1=true}
local ULTIMATE=move('C')
local TIMELINE='/Script/LegoAbility.LegoAbility:PlayTimeline'
local ATTACK_PHASE='/MagCombatAbilities/Actions/GAAction_ActionPhase.GAAction_ActionPhase_C:Received_ActionBegin'
local SWITCH=move('SWT')
local INPUT='/PBZInput/InputActions/IA_Execution.IA_Execution'
local INPUT_UTILS='/Script/SGameInputSystem.AbilityInputUtils:'
local DANCE_BULLETS='/PBZCombatAsset/ActorData/Players/Hun/BulletData/SlitheringSword/Attack/'
local function danceBullet(segment)
    local name='B_Hun_SlitheringSword_Potential_'..segment
    return DANCE_BULLETS..name..'.'..name
end
local LAST_DANCE_BULLET=danceBullet('05')

function M.new(N,protection,playFilledSegments)
    local s={hooks={},callbacks={}}
    local function owner(c,ability)
        return c and c.alive and N.valid(ability) and N.sameRef(N.ref(c.pawn),ability:GetAvatarActorFromActorInfo())
    end
    local function class(ability)
        return N.valid(ability) and N.path(ability:GetClass()) or ''
    end
    local function finishExecution(c,reason)
        local entry=s.execution
        if not entry then return end
        s.execution=nil
        local state=entry.state
        if state.generation==entry.generation and c and c.scope==entry.scope and c.now>=state.now then
            state:advance(c.now)
        end
        if state:endExecutionPause(entry) then N.log('RED execution drain resumed reason='..reason)end
    end
    local function eligibleAttack(path)
        return path and path:sub(1,#ROOT)==ROOT and path~=DANCE and path~=FLOWER and path~=SWITCH
    end
    local function loaded(path)
        local result=N.find(path)
        if not result and type(LoadAsset)=='function' then result=LoadAsset(path) end
        return N.valid(result) and result or nil
    end
    local function offerFor(window,c)
        local state=window.core
        if c and c.alive and window.scope==c.scope and state then
            return state:redOffer(c.now)
        end
    end
    local function finish(completed,reason)
        local entry=s.dance
        if not entry then return end
        s.dance=nil
        protection:endDance(entry,'five-hit ended: '..reason)
        s.followup=completed and entry.followup or nil
        if not entry.settled then entry.settled=true;entry.done(completed,completed)end
        N.log('RED dance ended completed='..tostring(completed)..' mode='..entry.state.mode..' reason='..reason)
    end
    local function abortDance(c,entry)
        if s.dance~=entry then return end
        entry.protectionFailed=true
        if not entry.settled then entry.settled=true;entry.done(false,false)end
        protection:endDance(entry,'five-hit protection rejected')
        local a=N.resolve(entry.ability)
        if not a or not a.bIsActive or a.ActivationCount~=entry.activation then
            finish(false,'protection rejected');return
        end
        if not c or not c.alive or c.scope~=entry.scope then finish(false,'protection failure scope expired');return end
        if not owner(c,a)or c.scope~=entry.scope or (entry.cancelAttempts or 0)>=3
            or entry.cancelAfter and c.now<entry.cancelAfter then return end
        entry.cancelAttempts=(entry.cancelAttempts or 0)+1;entry.cancelAfter=c.now+.2
        local ok,cancelled=pcall(N.forceCancelAction,c,a)
        if ok and cancelled and s.dance==entry then finish(false,'protection rejected and cancelled')end
        if not ok or not cancelled then N.log('RED protection failure cancellation failed attempt='..entry.cancelAttempts)end
    end
    local function timelineRate(task)
        local ok,rate=pcall(function() return task.SwapTimelinePlayRate end)
        if ok and type(rate)=='number' and rate>0 and rate<math.huge then return rate end
    end
    local function writeRate(lease,task,value)
        -- Register the intended value before a setter that can throw after
        -- applying it, so subsequent cleanup can still identify our value.
        lease.applied=value
        local ok,why=pcall(function()
            task:SetPlayRate(value)
            local actual=timelineRate(task)
            assert(not actual or math.abs(actual-value)<.0001,'attack speed apply readback differs')
        end)
        if not ok then lease.cleanup=true;error(why,0)end
    end
    local function releaseSpeed()
        local lease=s.speed
        if not lease then return end
        local ability=N.resolve(lease.ability)
        if ability and ability.bIsActive and ability.ActivationCount==lease.activation
            and N.sameRef(lease.pawn,ability:GetAvatarActorFromActorInfo())then
            local task=ability:GetPlayTimelineTask()
            if N.sameRef(lease.task,task) and N.sameRef(lease.timeline,N.object(task.Timeline)) then
                local rate=timelineRate(task)
                if not lease.foreign and (not rate or math.abs(rate-lease.base)<.0001 or math.abs(rate-lease.applied)<.0001)then
                    assert((lease.restoreAttempts or 0)<3,'attack speed restore retry limit; lease retained')
                    lease.restoreAttempts=(lease.restoreAttempts or 0)+1
                    task:SetPlayRate(lease.base)
                    local restored=timelineRate(task)
                    assert(not restored or math.abs(restored-lease.base)<.0001,'attack speed restore readback differs')
                end
            end
        end
        s.speed=nil
    end
    local function isRed(mode)
        return mode=='red_pending' or mode=='red_active'
    end
    local function failedTimeline(timeline)
        local name=timeline:GetFName():ToString()
        return name=='Failed' or name:match('^Failed_%d+$')~=nil
    end
    local function boostTimeline(state,ability,task,timeline,source,redMultiplier)
        local multiplier=state:attackSpeed(redMultiplier or state.cfg.redSpeedMultiplier)
        local lease=s.speed
        if lease and lease.cleanup then releaseSpeed();return end
        if lease and lease.activation==ability.ActivationCount and N.sameRef(lease.ability,ability)
            and N.sameRef(lease.task,task) and N.sameRef(lease.timeline,timeline)then
            if lease.foreign then return end
            local current=timelineRate(task)
            if current and math.abs(current-lease.applied)>.0001 then lease.foreign=true;return end
            local applied=lease.base*multiplier
            if math.abs(applied-lease.applied)<.0001 then return end
            if multiplier==1 then releaseSpeed();return end
            writeRate(lease,task,applied)
            return
        end
        releaseSpeed()
        if multiplier==1 then return end
        local stock=timelineRate(task)
        local base=stock or 1
        local applied=base*multiplier
        s.speed={ability=N.ref(ability),activation=ability.ActivationCount,task=N.ref(task),
            timeline=N.ref(timeline),base=base,applied=applied,state=state,generation=state.generation,
            scope=state.scope,pawn=N.ref(ability:GetAvatarActorFromActorInfo())}
        writeRate(s.speed,task,applied)
        N.log(('RED timeline speed set base=%.3f rate=%.3f activation=%d base_source=%s move=%s'):format(
            base,applied,s.speed.activation,stock and 'native' or 'default',source))
    end
    local function boostDance(ability,expectedTimeline)
        local entry=s.dance
        if not entry or entry.state.mode=='gold' or not N.sameRef(entry.ability,ability)
            or ability.ActivationCount~=entry.activation then return end
        local task=ability:GetPlayTimelineTask()
        if not N.valid(task) then return end
        local timeline=N.object(task.Timeline)
        if not N.valid(timeline) or (expectedTimeline and not N.sameRef(N.ref(timeline),expectedTimeline)) then return end
        if failedTimeline(timeline) then entry.failed=true;return end
        boostTimeline(entry.state,ability,task,timeline,'five-hit')
    end
    local function observeAttack(c,state,ability,expectedTimeline)
        if not isRed(state.mode)and state:attackSpeed(1)==1 and not s.speed then return end
        if not N.valid(ability) or not ability.bIsActive
            or type(ability.ActivationCount)~='number' then return end
        local path=class(ability)
        if not eligibleAttack(path) or not owner(c,ability) then return end
        local task=ability:GetPlayTimelineTask()
        if not N.valid(task) then return end
        local timeline=N.object(task.Timeline)
        if not N.valid(timeline) or (expectedTimeline and not N.sameRef(N.ref(timeline),expectedTimeline))
            or failedTimeline(timeline) then return end
        state:advance(c.now)
        if isRed(state.mode)and state:attack('SlitheringSword',false,true) then
            N.log('RED first attack: '..path..' energy='..state.energy..' drain_seconds='..state.cfg.redDrainSeconds)
        end
        if state.mode~='red_dance'then
            boostTimeline(state,ability,task,timeline,'attack',state.mode=='red_active'and state.cfg.redSpeedMultiplier or 1)
        end
    end
    function s:observeDanceBullet(context)
        local entry=self.dance
        if not entry or not entry.ability or entry.lastSlash then return end
        local ok,why=pcall(function()
            local module=N.object(context)
            if not N.valid(module) or N.path(module:GetClass())~='/Script/PBZCombatAsset.PBZ_BulletAttackModule' then return end
            local path=N.path(N.object(module.BulletData))
            if path~=LAST_DANCE_BULLET then return end
            local bullet=N.object(module.Bullet)
            if not N.valid(bullet) then return end
            local ability=N.object(bullet.BulletSourceAbility)
            if not N.sameRef(entry.ability,ability) or entry.activation~=ability.ActivationCount then return end
            local c=N.context()
            if not owner(c,ability) or c.scope~=entry.scope or not N.softSword(c)
                or not N.sameRef(N.ref(c.pawn),N.object(bullet.BulletOwnerAvatar)) then return end
            entry.lastSlash=true
            N.log('RED fifth slash emitted activation='..entry.activation)
        end)
        if not ok and self.bulletError~=tostring(why) then
            self.bulletError=tostring(why)
            N.log('RED fifth slash observation failed: '..self.bulletError)
        end
    end
    function s:clear(state)
        finishExecution(nil,'window cleared')
        local ok,why=pcall(releaseSpeed)
        if not ok then N.log('RED speed cleanup failed: '..tostring(why)) end
        if self.dance and self.dance.state==state then finish(false,'window cleared') end
        if state and (state.mode=='red_dance' or state.mode=='red_pending' or state.mode=='red_active') then
            state:switchWeapon()
        end
        self.flower=nil
        self.flowerOffer=nil
        self.inputOffer=nil
        self.followup=nil
        self.execution=nil
    end
    function s:activate(c,state,_,done)
        self.lastActivationFailure=nil
        local stage='preflight'
        local function reject(reason)
            self.lastActivationFailure=stage..': '..tostring(reason)
            N.log('RED activation rejected '..self.lastActivationFailure)
            return false
        end
        if not self.ready then return reject('hooks not ready') end
        if self.dance then return reject('another owned five-hit is pending') end
        if not c or not c.alive or state.scope~=c.scope then return reject('player scope changed') end
        -- A Lua reference table does not keep the Unreal class alive. Reacquire
        -- only this exact asset on an invalid cache or a new player/world scope.
        local ok,cls,utils,handle=pcall(function()
            stage='class resolve'
            local class=N.resolve(self.danceClass)
            if not class or self.danceClassScope~=c.scope then
                class=loaded(DANCE)
                assert(class,'five-hit class unavailable')
                assert(N.path(class)==DANCE,'unexpected five-hit class identity')
                self.danceClass=N.ref(class)
                self.danceClassScope=c.scope
                N.log('RED five-hit class reacquired for current scope')
            end
            stage='ability utilities'
            local library=assert(N.find('/Script/SGameUtils.Default__AbilityUtils'),'AbilityUtils unavailable')
            stage='ability lookup'
            local found=library:FindAbilityByClass(c.asc,class)
            return class,library,found
        end)
        if not ok then return reject(cls) end
        local entry={state=state,done=done,scope=c.scope,deadline=c.now+1}
        self.dance=entry
        local activated,accepted=pcall(function()
            stage='flower handoff'
            local flower=N.resolve(self.flower)
            self.flower=nil
            if owner(c,flower) and flower.bIsActive and not N.forceCancelAction(c,flower) then return false end
            if handle and type(handle.Handle)=='number' and handle.Handle>=0 then
                stage='activate existing ability'
                return c.asc:TryActivateAbilityByClass(cls,false)
            end
            stage='grant and activate once'
            local granted=c.asc:K2_GiveAbilityAndActivateOnce(cls,1,-1)
            return granted and type(granted.Handle)=='number' and granted.Handle>=0
        end)
        if entry.protectionFailed then return reject('five-hit protection failed')end
        if not activated or not accepted then
            if self.dance==entry then self.dance=nil;protection:endDance(entry,'five-hit activation rejected') end
            return reject(accepted)
        end
        return 'pending'
    end
    function s:update(c,window)
        local execution=self.execution
        if execution then
            local state=execution.state
            local ability=N.resolve(execution.ability)
            if not c or not c.alive or c.scope~=execution.scope or c.now<state.now
                or state.generation~=execution.generation or state.mode~='red_active'
                or not owner(c,ability) or not ability.bIsActive or ability.ActivationCount~=execution.activation
                or not N.softSword(c) then
                finishExecution(c,'native execution or owner ended')
            end
        end
        local active=self.dance
        if active then
            local ability=N.resolve(active.ability)
            if active.protectionFailed then
                abortDance(c,active)
            elseif not c or not c.alive or c.scope~=active.scope or not N.softSword(c) then
                finish(false,'player or weapon changed')
            elseif active.ability and (not ability or not ability.bIsActive or ability.ActivationCount~=active.activation) then
                finish(false,'native ability ended without a completion callback')
            elseif not active.ability and c.now>=active.deadline then
                finish(false,'no native activation callback')
            elseif ability and active.state.mode=='red_dance' then
                boostDance(ability)
            end
        end
        local state=window.core or self.live
        local mode=state and state.mode
        local speedEligible=c and c.alive and state and c.scope==state.scope and c.now>=state.now and N.softSword(c)
        if speedEligible then
            state:advance(c.now)
            local followup=self.followup
            self.followup=nil
            if followup then
                local ability=N.resolve(followup.ability)
                if ability and ability.ActivationCount==followup.activation then
                    local timeline=N.resolve(followup.timeline)
                    if timeline then observeAttack(c,state,ability,timeline) end
                end
            end
            -- Same local montage-owner lookup as the pursuit and dodge adapters.
            local montage=c.asc.LocalAnimMontageInfo
            if montage then observeAttack(c,state,N.object(montage.AnimatingAbility)) end
        end
        mode=state and state.mode
        if self.speed then
            local lease=self.speed
            local a=N.resolve(lease.ability)
            if lease.cleanup or not speedEligible or lease.state~=state or lease.generation~=state.generation
                or lease.scope~=c.scope or not owner(c,a)or not a.bIsActive or a.ActivationCount~=lease.activation then
                releaseSpeed()
            elseif self.dance and N.sameRef(self.dance.ability,a)and a.ActivationCount==self.dance.activation then
                boostDance(a)
            elseif eligibleAttack(class(a))and state.mode~='red_dance'then
                observeAttack(c,state,a)
            else releaseSpeed()end
        end
        if isRed(self.lastMode) and not isRed(mode) then
            N.log('RED left active cycle reason='..tostring(state and state.reason or 'weapon or scope changed'))
        end
        self.lastMode=mode
        local offer=offerFor(window,c)
        if not offer then self.inputOffer=nil;self.flower=nil;self.flowerOffer=nil;return end
        if not self.ready or not N.softSword(c) then return end
        local game=N.find('/Script/Engine.Default__GameplayStatics')
        if not game or game:IsGamePaused(c.pawn) then return end
        if offer.input and not window.cast then
            if self.flowerOffer~=offer then self.flower=nil end
            window:chooseRed(c,offer,offer.input)
            self.flower=nil;self.flowerOffer=nil
            return
        end
        if offer.input then return end
        local input=N.resolve(self.input)
        if not input then
            input=loaded(INPUT)
            self.input=N.ref(input)
        end
        local utils=N.find('/Script/SGameInputSystem.Default__SGameInputUtils')
        local component=utils and utils:GetSGameInputComponent(c.pawn)
        if not input or not N.valid(component) then return end
        local down=component:IsHolding(input)==true
        local firstUpdate=self.inputOffer~=offer
        if firstUpdate then
            self.inputOffer=offer
            self.inputDown=down and component:GetHoldTime(input)>c.now-offer.showAt+.05
        end
        local pressed=down and not self.inputDown
        self.inputDown=down
        if pressed then
            if self.flowerOffer~=offer then self.flower=nil end
            window:chooseRed(c,offer,'IA_Execution press')
        end
    end
    function s:install(window,live,allowSword)
        self.live=live
        local executionStarted
        local function hook(path,native,callback)
            if self.hooks[path] then return true end
            if allowSword==false and path:sub(1,#ROOT)==ROOT then return false end
            local fn=N.find(path)
            if not fn then return false end
            assert(((fn:GetFunctionFlags()&0x400)~=0)==native,'red hook ABI changed: '..path)
            local wrapped=function(...)
                local ok,result=pcall(callback,...)
                if ok then return result end
                if result~=self.error then self.error=result;N.log('RED hook failed: '..tostring(result)) end
            end
            local installed,why=pcall(function()
                if native then RegisterHook(path,wrapped,function()end) else RegisterHook(path,wrapped) end
            end)
            if not installed then
                local message=tostring(why)
                if not native and path:find('/Abilities/SlitheringSword/',1,true)
                    and message:find("Was unable to register a hook with Lua function 'RegisterHook'",1,true)
                    and message:find('FunctionName: '..path..'\n',1,true)
                    and message:match('UFunction::Func: 0x0[\r\n]')
                    and message:find('FUNC_Native: 0',1,true) then return false end
                error(why,0)
            end
            self.callbacks[#self.callbacks+1]=wrapped
            self.hooks[path]=true
            return true
        end
        local function executionInput(_,asc,rawInput)
            if not window.core or N.path(N.object(rawInput))~=INPUT then return end
            local c=N.context()
            local offer=offerFor(window,c)
            if offer and N.sameRef(N.ref(c.asc),N.object(asc)) and (self.inputOffer~=offer or not self.inputDown) then
                -- Let the native input finish dispatching before switching the action.
                offer.input=offer.input or 'IA_Execution event'
            end
        end
        hook(INPUT_UTILS..'TryActivateAbilitiesByTagAndInput',true,executionInput)
        hook(INPUT_UTILS..'TryActivateAbilityByClassAndInput',true,executionInput)
        local flowerStart=hook(FLOWER..':K2_ActivateAbility',false,function(context)
            if not window.core then return end
            local c=N.context()
            local offer=offerFor(window,c)
            local ability=N.object(context)
            if offer and owner(c,ability) then
                self.flower=N.ref(ability)
                self.flowerOffer=offer
                offer.input=offer.input or 'native Sword Blossom'
            end
        end)
        if allowSword~=false and not N.resolve(self.danceClass) then self.danceClass=N.ref(loaded(DANCE)) end
        local danceStart=hook(DANCE..':K2_ActivateAbility',false,function(context)
            local entry=self.dance
            if not entry or entry.ability or entry.state~=window.core then return end
            local ability=N.object(context)
            if class(ability)~=DANCE or type(ability.ActivationCount)~='number' then return end
            local c=N.context()
            if not owner(c,ability) or c.scope~=entry.scope or not N.softSword(c) then return end
            entry.ability=N.ref(ability)
            entry.activation=ability.ActivationCount
            entry.state:advance(c.now)
            local protected,granted=pcall(protection.grantDance,protection,c,entry)
            if not protected or granted~=true then
                N.log('RED five-hit protection failed; activation rejected')
                abortDance(c,entry);return
            end
            if self.dance~=entry then return end
            entry.done('started',true)
            N.log('RED native five-hit activated energy='..entry.state.energy..' activation='..entry.activation)
        end)
        local timeline=hook(TIMELINE,true,function(context,rawTimeline)
            if executionStarted then executionStarted(context,true,rawTimeline)end
            if not self.dance then return end
            local state=window.core
            local ability=N.object(context)
            local entry=self.dance
            if entry.state~=state or not N.sameRef(entry.ability,ability) or entry.activation~=ability.ActivationCount then return end
            local nativeTimeline=N.object(rawTimeline)
            if not N.valid(nativeTimeline) then return end
            if failedTimeline(nativeTimeline) then entry.failed=true end
            N.log('RED five-hit timeline='..nativeTimeline:GetFName():ToString()..' activation='..entry.activation)
        end)
        local phase=hook(ATTACK_PHASE,false,function(context)
            local state=window.core or live
            if not state then return end
            if not self.dance and not isRed(state.mode)and state:attackSpeed(1)==1 and not self.speed then return end
            local action=N.object(context)
            if not N.valid(action) then return end
            local ability=action:GetAbility()
            if class(ability)==DANCE then
                boostDance(ability,action:GetTimeline())
                return
            end
            if not eligibleAttack(class(ability)) then return end
            local c=N.context()
            if not c or not c.alive or c.scope~=state.scope or not N.softSword(c) then return end
            local timeline=action:GetTimeline()
            local entry=self.dance
            if entry and entry.ability and entry.state==state and state.mode=='red_dance' and owner(c,ability)
                and N.valid(timeline) and type(ability.ActivationCount)=='number' then
                entry.followup={ability=N.ref(ability),activation=ability.ActivationCount,timeline=N.ref(timeline)}
            end
            observeAttack(c,state,ability,timeline)
        end)
        local function executionEnded(context)
            local entry=self.execution
            if not entry then return end
            local ability=N.object(context)
            if not N.sameRef(entry.ability,ability) or ability.ActivationCount~=entry.activation then return end
            finishExecution(N.context(),'native end')
        end
        local function ended(context,cancelled)
            executionEnded(context)
            if self.ultimate and self.ultimate.active then self.ultimate:ended(N.context(),N.object(context))end
            local entry=self.dance
            if not entry or not entry.ability then return end
            local ability=N.object(context)
            if not N.sameRef(entry.ability,ability) or ability.ActivationCount~=entry.activation then return end
            local c=N.context()
            local valid=owner(c,ability) and c.scope==entry.scope and N.softSword(c)
            if valid then entry.state:advance(c.now) end
            local wasCancelled=N.unwrap(cancelled)
            finish(not entry.protectionFailed and valid and type(wasCancelled)=='boolean' and not entry.failed,
                'native end activation='..entry.activation..' cancelled='..tostring(wasCancelled)..
                ' fifth_slash='..tostring(entry.lastSlash==true)..' failed_timeline='..tostring(entry.failed==true))
        end
        local endHeavy=hook(HEAVY..':K2_OnEndAbility',false,ended)
        local endAction=hook(ACTION..':K2_OnEndAbility',false,ended)
        local endExecution=hook(EXEC..':K2_OnEndAbility',false,executionEnded)
        local endSimple=hook(SIMPLE_BASE..':K2_OnEndAbility',false,executionEnded)
        if self.ultimate then
            self.ultimateReady=hook(ULTIMATE..':K2_ActivateAbility',false,function(context)
                local a=N.object(context);local c=N.context()
                if not owner(c,a)or not a.bIsActive then return end
                local task=a:GetPlayTimelineTask()
                if N.valid(task)then self.ultimate:begin(c,a,N.object(task.Timeline))end
            end)
        end
        local function cost(context)
            if s.readingCost then return end
            local state=window.core
            if not state or (state.mode~='red_active' and state.mode~='red_pending') then return end
            local ability=N.object(context)
            if not eligibleAttack(class(ability)) then return end
            local c=N.context()
            if not owner(c,ability) or window.scope~=c.scope or not N.softSword(c) then return end
            state:advance(c.now)
            if state.mode~='red_active' and state.mode~='red_pending' then return end
            if state:canChargeGold() and state:goldHeld() then return end
            if state.cfg.redShachiCostMultiplier==0 then return 0 end
            if state.cfg.redShachiCostMultiplier==1 then return end
            -- Re-enter the exact getter with our override disabled, preserving
            -- native accessories and subclass calculations instead of copying them.
            s.readingCost=true
            local ok,base=pcall(function()return ability['Get Shachi Cost'](ability)end)
            s.readingCost=false
            assert(ok,base)
            assert(type(base)=='number' and base==base and math.abs(base)<math.huge,'invalid native Shachi cost')
            return base*state.cfg.redShachiCostMultiplier
        end
        local groundCost=hook(HEAVY..':Get Shachi Cost',false,cost)
        hook(AIR..':Get Shachi Cost',false,cost)
        executionStarted=function(context,fromTimeline,rawTimeline)
            local c=N.context()
            local ability=N.object(context)
            if not owner(c,ability) or not ability.bIsActive or not N.softSword(c)
                or type(ability.ActivationCount)~='number' then return end
            local state=window.scope==c.scope and window.core or live
            if not state or state.scope~=c.scope or c.now<state.now then return end
            if state.mode~='purple' and state.mode~='red_active' then return end
            local path=class(ability)
            local simple=path==SIMPLE
            if simple then
                local timeline=N.object(rawTimeline)
                if fromTimeline~=true or not N.valid(timeline)or not SIMPLE_TIMELINES[timeline:GetFName():ToString()]then return end
            elseif fromTimeline==true then
                local executionClass=N.find(EXEC)
                if not N.valid(executionClass)or not ability:IsA(executionClass)then return end
            end
            -- Scripted Shadow Weapon pursuits share the native combat execution base.
            local shachiClass=N.find(SHACHI_EXEC)
            if state.mode~='red_active' and shachiClass and ability:IsA(shachiClass) then return end
            if not simple then
                local info=ability['Execution Info']
                local target=info and N.object(info.Target)
                if not info or info.IsTarget~=false or not N.sameRef(N.ref(c.pawn),N.object(info.Executor))
                    or not N.valid(target) or N.sameRef(N.ref(c.pawn),target)
                    or not N.sameRef(N.ref(c.world),target:GetWorld()) then return end
            end
            state:advance(c.now)
            local id=path..'@'..ability:GetAddress()..'/'..ability.ActivationCount
            local before=state.energy
            local restored,previousTier,tier=state:execution(id,true)
            if restored then
                if state.mode=='red_active' then
                    finishExecution(c,'next execution')
                    local entry={state=state,generation=state.generation,scope=c.scope,
                        ability=N.ref(ability),activation=ability.ActivationCount}
                    if entry.ability and state:beginExecutionPause(entry) then self.execution=entry end
                end
                N.log(('MOMENTUM execution started move=%s mode=%s energy=%g->%g gained=%g'):format(
                    path,state.mode,before,state.energy,state.energy-before))
                if playFilledSegments and tier>previousTier then playFilledSegments(previousTier+1,tier) end
            end
        end
        local execution=hook(EXEC..':Play Execution',false,executionStarted)
        local shachiExecution=hook(SHACHI_EXEC..':Play Execution',false,executionStarted)
        self.executionReady=execution and shachiExecution and endExecution and endSimple
        self.sharedReady=timeline and phase and endHeavy and endAction and groundCost and self.executionReady
        self.ready=flowerStart and danceStart and timeline and phase and endHeavy and endAction and groundCost
        if self.ready and not self.announced then self.announced=true;N.log('RED native dance and attack hooks ready') end
    end
    return s
end
return M
