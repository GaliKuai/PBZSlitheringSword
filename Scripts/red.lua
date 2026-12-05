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
local TIMELINE='/Script/LegoAbility.LegoAbility:PlayTimeline'
local INPUT='/PBZInput/InputActions/IA_Execution.IA_Execution'
local INPUT_UTILS='/Script/SGameInputSystem.AbilityInputUtils:'

function M.new(N,protection)
    local s={hooks={},callbacks={}}
    local function owner(c,ability)
        return c and c.alive and N.valid(ability) and N.sameRef(N.ref(c.pawn),ability:GetAvatarActorFromActorInfo())
    end
    local function class(ability)
        return N.valid(ability) and N.path(ability:GetClass()) or ''
    end
    local function eligibleAttack(path)
        return path:sub(1,#ROOT)==ROOT and path~=DANCE and path~=move('SWT')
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
        protection:endDance(entry)
        entry.done(completed,completed)
        N.log('RED dance ended completed='..tostring(completed)..' mode='..entry.state.mode..' reason='..reason)
    end
    function s:clear(state)
        if self.dance and self.dance.state==state then finish(false,'window cleared') end
        if state and (state.mode=='red_dance' or state.mode=='red_pending' or state.mode=='red_active') then
            state:switchWeapon()
        end
        self.flower=nil
        self.flowerOffer=nil
        self.inputOffer=nil
        self.execution=nil
    end
    function s:activate(c,state,_,done)
        local cls=N.resolve(self.danceClass)
        local utils=N.find('/Script/SGameUtils.Default__AbilityUtils')
        if not self.ready or not cls or not utils or self.dance then return false end
        local handle=utils:FindAbilityByClass(c.asc,cls)
        local entry={state=state,done=done,scope=c.scope,deadline=c.now+1}
        self.dance=entry
        local ok,accepted=pcall(function()
            local flower=N.resolve(self.flower)
            self.flower=nil
            if owner(c,flower) and flower.bIsActive and not N.forceCancelAction(c,flower) then return false end
            if handle and type(handle.Handle)=='number' and handle.Handle>=0 then
                return c.asc:TryActivateAbilityByClass(cls,false)
            end
            local granted=c.asc:K2_GiveAbilityAndActivateOnce(cls,1,-1)
            return granted and type(granted.Handle)=='number' and granted.Handle>=0
        end)
        if not ok or not accepted then
            if self.dance==entry then self.dance=nil;protection:endDance(entry) end
            N.log('RED dance rejected: '..tostring(accepted))
            return false
        end
        return 'pending'
    end
    function s:update(c,window)
        local active=self.dance
        if active then
            local ability=N.resolve(active.ability)
            if not c or not c.alive or c.scope~=active.scope or not N.softSword(c) then
                finish(false,'player or weapon changed')
            elseif active.ability and (not ability or not ability.bIsActive or ability.ActivationCount~=active.activation) then
                finish(false,'native ability ended without a completion callback')
            elseif not active.ability and c.now>=active.deadline then
                finish(false,'no native activation callback')
            end
        end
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
    function s:install(window)
        local function hook(path,native,callback)
            if self.hooks[path] then return true end
            local fn=N.find(path)
            if not fn then return false end
            assert(((fn:GetFunctionFlags()&0x400)~=0)==native,'red hook ABI changed: '..path)
            local wrapped=function(...)
                local ok,result=pcall(callback,...)
                if ok then return result end
                if result~=self.error then self.error=result;N.log('RED hook failed: '..tostring(result)) end
            end
            self.callbacks[#self.callbacks+1]=wrapped
            if native then RegisterHook(path,wrapped,function()end) else RegisterHook(path,wrapped) end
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
        if not self.danceClass then self.danceClass=N.ref(loaded(DANCE)) end
        local danceStart=hook(DANCE..':K2_ActivateAbility',false,function(context)
            local entry=self.dance
            if not entry or entry.ability or entry.state~=window.core then return end
            local ability=N.object(context)
            if class(ability)~=DANCE or type(ability.ActivationCount)~='number' then return end
            local c=N.context()
            if not owner(c,ability) or c.scope~=entry.scope or not N.softSword(c) then return end
            entry.ability=N.ref(ability)
            entry.activation=ability.ActivationCount
            protection:grantDance(c,entry)
            entry.done('started',true)
            N.log('RED native five-hit activated energy='..entry.state.energy..' activation='..entry.activation)
        end)
        local timeline=hook(TIMELINE,true,function(context,rawTimeline,rate)
            local state=window.core
            if not state or (not self.dance and state.mode~='red_pending' and state.mode~='red_active') then return end
            local ability=N.object(context)
            local path=class(ability)
            if path~=DANCE and not eligibleAttack(path) then return end
            local c=N.context()
            if not owner(c,ability) or window.scope~=c.scope or not N.softSword(c) then return end
            local nativeTimeline=N.object(rawTimeline)
            if not N.valid(nativeTimeline) then return end
            if path==DANCE then
                local entry=self.dance
                if entry and entry.state==state and N.sameRef(entry.ability,ability) and entry.activation==ability.ActivationCount then
                    local name=nativeTimeline:GetFName():ToString()
                    if name=='Failed' then entry.failed=true end
                    N.log('RED five-hit timeline='..name..' activation='..entry.activation)
                end
                return
            end
            if nativeTimeline:GetFName():ToString()=='Failed' then return end
            state:advance(c.now)
            if state:attack('SlitheringSword',false,true) then N.log('RED first attack: '..path) end
            if state.mode=='red_active' and state.cfg.redSpeedMultiplier~=1 then
                local base=N.unwrap(rate)
                if type(base)=='number' and base>0 then rate:set(base*state.cfg.redSpeedMultiplier) end
            end
        end)
        local function ended(context,cancelled)
            local entry=self.dance
            if not entry or not entry.ability then return end
            local ability=N.object(context)
            if not N.sameRef(entry.ability,ability) or ability.ActivationCount~=entry.activation then return end
            local c=N.context()
            local valid=owner(c,ability) and c.scope==entry.scope and N.softSword(c)
            if valid then entry.state:advance(c.now) end
            local wasCancelled=N.unwrap(cancelled)
            finish(valid and wasCancelled==false and not entry.failed,
                'native end activation='..entry.activation..' cancelled='..tostring(wasCancelled)..' failed_timeline='..tostring(entry.failed==true))
        end
        local endHeavy=hook(HEAVY..':K2_OnEndAbility',false,ended)
        local endAction=hook(ACTION..':K2_OnEndAbility',false,ended)
        local function cost(context)
            local state=window.core
            if not state or (state.mode~='red_active' and state.mode~='red_pending') then return end
            local ability=N.object(context)
            if not eligibleAttack(class(ability)) then return end
            local c=N.context()
            if not owner(c,ability) or window.scope~=c.scope or not N.softSword(c) then return end
            state:advance(c.now)
            if state.mode~='red_active' and state.mode~='red_pending' then return end
            if state.cfg.redShachiCostMultiplier==0 then return 0 end
        end
        local groundCost=hook(HEAVY..':Get Shachi Cost',false,cost)
        hook(AIR..':Get Shachi Cost',false,cost)
        hook(EXEC..':K2_OnEndAbility',false,function(context,cancelled)
            local state=window.core
            if not state or state.mode~='red_active' or N.unwrap(cancelled)~=false then return end
            local c=N.context()
            local ability=N.object(context)
            if not owner(c,ability) or c.scope~=window.scope or not N.softSword(c) then return end
            state:advance(c.now)
            local id=ability:GetAddress()..'/'..tostring(ability.ActivationCount)
            if state:execution(id,true) then N.log('RED execution restored energy='..state.energy) end
        end)
        self.ready=flowerStart and danceStart and timeline and endHeavy and endAction and groundCost
        if self.ready and not self.announced then self.announced=true;N.log('RED native dance and attack hooks ready') end
    end
    return s
end
return M
