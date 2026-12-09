-- The native Shadow Arm input, scoped to this mod's explicit target/window.
-- No key remapping, synthetic input, UObject enumeration or widget hooks.
local M={}
local INPUT='/PBZInput/InputActions/IA_ShachiAbility.IA_ShachiAbility'
local HOLD='/PBZInput/InputActions/IA_ShachiAbility_Hold.IA_ShachiAbility_Hold'
local CAN='/PBZCombatAsset/Prototypes/Abilities/Base/BP_ShachiAbility_Base.BP_ShachiAbility_Base_C:K2_CanActivateAbility'
local EXECUTION_CAN='/SGameExecution/GA/GA_PerformExecutionBase.GA_PerformExecutionBase_C:K2_CanActivateAbility'
local SHACHI_SELECTOR='/PBZCombatAsset/Prototypes/Abilities/GA_PerformShachiWeaponExecution.GA_PerformShachiWeaponExecution_C'
local EXECUTION_CHANNEL='/Script/SGameExecution.ExecutionComponent:CanPerformExecution'
local INPUT_UTILS='/Script/SGameInputSystem.AbilityInputUtils:'
local INPUT_EVENTS={'TryActivateAbilitiesByTagAndInput','TryActivateAbilityByTagAndInput',
    'TryActivateAbilityByClassAndInput','TryActivateAbilityByClassAndInputWithEvent'}
function M.new(N,window,UI,schedule)
    local s={hooks={},callbacks={},down=false}
    local function same(a,b)return N.valid(a)and N.valid(b)and a:GetAddress()==b:GetAddress()and N.path(a)==N.path(b)end
    local function resolveAction(path)
        local action=N.find(path)
        if not action and type(LoadAsset)=='function'then action=LoadAsset(path)end
        assert(N.valid(action),'Shadow Arm input unavailable: '..path)
        return action
    end
    function s:active(c)
        local core=window.core
        local w=core and (core.window or window.cast and window.cast.offer)
        local redChoice=core and (core.window and core.window.redChoice or window.cast and window.cast.redChoice)
        return window.armed and c and c.alive and c.scope==window.scope and w and not w.pursuitUnavailable and not core.selection
            and not (redChoice and redChoice.input)
            and (not w.showAt or c.now>=w.showAt)
            and (not w.untilTime or c.now<w.untilTime) and N.validTarget(c,w.target)and not self.paused and w or nil
    end
    function s:choose(c,source,fromBuffer)
        local w=self:active(c)
        if not w or self.queued or (not self.visible and not fromBuffer) then return false end
        self.queued=true
        local ok,accepted=pcall(function()return window:choose(c,w,not fromBuffer)end)
        self.queued=false
        if not ok then N.log('QTE choice failed: '..tostring(accepted));return false end
        if accepted then UI:remove();self.visible=false;N.log('QTE original input accepted source='..source)end
        return accepted==true
    end
    function s:handoff(w)
        local c=N.context()
        if not w.buffered then return end
        if self:active(c)~=w then
            window:rejectPursuit(w,'pursuit conditions changed before handoff')
            return
        end
        if assert(N.find('/Script/Engine.Default__GameplayStatics')):IsGamePaused(c.pawn) then
            window:rejectPursuit(w,'game paused')
            return
        end
        if not w.untilTime then
            window:interrupt(c,w)
            c=N.context()
        end
        if w.untilTime and self:active(c)==w then
            if not self:choose(c,'synchronized counter handoff',true) then
                window:rejectPursuit(w,'pursuit dispatch rejected')
            end
        else
            window:rejectPursuit(w,'counter did not hand off the pursuit')
        end
    end
    local function readPress(component)
        local press=N.resolve(s.input)
        local hold=N.resolve(s.heldInput)
        return (press and component:IsHolding(press)==true) or (hold and component:IsHolding(hold)==true) or false
    end
    local function inputStamp(c)
        -- Read one known action. Its clock identifies a press, not its age.
        local ok,stamp=pcall(function()
            local action=N.resolve(s.input)
            local playerInput=N.valid(c.pc) and c.pc.PlayerInput
            if not N.valid(playerInput) or not action then return end
            local instances=playerInput.ActionInstanceData
            if not instances:Contains(action) then return end
            return N.unwrap(instances:Find(action)).LastTriggeredWorldTime
        end)
        if ok and type(stamp)=='number' and stamp>0 and stamp<math.huge then return stamp end
    end
    function s:ownsInput(c,fromInput)
        local claim=self.inputClaim
        if not claim then return false end
        local component=N.resolve(claim.component)
        if not c or not c.alive or c.scope~=claim.scope or c.now<claim.lastTime
            or not same(N.resolve(claim.pawn),c.pawn) or not N.valid(component) then
            if c and N.tracePursuitInput then N.tracePursuitInput(c,'claim_clear','lifecycle')end
            self.inputClaim=nil;return false
        end
        claim.lastTime=c.now
        local ok,down=pcall(readPress,component)
        if not ok then
            self.inputClaim=nil
            N.log('QTE consumed input read failed: '..tostring(down))
            return false
        end
        if not down then
            local stamp=inputStamp(c)
            if fromInput and claim.released and stamp and claim.stamp and stamp~=claim.stamp then
                if N.tracePursuitInput then N.tracePursuitInput(c,'claim_clear','new_dispatch old='..tostring(claim.stamp)..' new='..tostring(stamp))end
                self.inputClaim=nil;return false
            end
            if not claim.released and c.now>claim.receivedAt then
                claim.stamp=stamp or claim.stamp
                claim.released=true
                if N.tracePursuitInput then N.tracePursuitInput(c,'release','stamp='..tostring(claim.stamp))end
            end
        elseif not claim.released then
            claim.stamp=inputStamp(c) or claim.stamp
        else
            local stamp=inputStamp(c)
            if not stamp or not claim.stamp or stamp~=claim.stamp then
                if N.tracePursuitInput then N.tracePursuitInput(c,'claim_clear','new_press old='..tostring(claim.stamp)..' new='..tostring(stamp))end
                self.inputClaim=nil;return false
            end
        end
        return true
    end
    local function receive(c,source)
        if s.down or not s.visible or not s.window or s:active(c)~=s.window then return false end
        s.down=true
        s.claimScope=c.scope
        local w=s.window
        local previous=s.inputClaim
        local costLease,previousCost
        if N.pursuitCost then costLease,previousCost=N.pursuitCost:begin(c) end
        s.inputClaim={scope=c.scope,pawn=N.ref(c.pawn),component=s.inputComponent,
            stamp=inputStamp(c),receivedAt=c.now,lastTime=c.now}
        if N.tracePursuitInput then N.tracePursuitInput(c,'accepted','source='..source..' stamp='..tostring(s.inputClaim.stamp))end
        if not s:choose(c,source) then
            s.inputClaim=previous
            if N.pursuitCost then N.pursuitCost:rollback(costLease,previousCost)end
            return false
        end
        schedule(function()
            local ok,why=pcall(s.handoff,s,w)
            if not ok then window:rejectPursuit(w,tostring(why)) end
        end)
        return true
    end
    local function hook(path,pre,post,native)
        if s.hooks[path]then return true end
        local f=N.find(path);if not f then return false end
        assert(((f:GetFunctionFlags()&0x400)~=0)==native,'QTE input hook ABI changed: '..path)
        local function safe(callback)
            if not callback then return end
            local wrapped=function(...)
                local ok,value=pcall(callback,...)
                if not ok then pcall(function()s:fail(nil,value)end);return end
                return value
            end
            s.callbacks[#s.callbacks+1]=wrapped;return wrapped
        end
        RegisterHook(path,safe(pre),safe(post));s.hooks[path]=true;return true
    end
    function s:install()
        -- Ordinary Shadow Arm activations share this base. The pursuit
        -- execution is on a separate inheritance chain.
        local function gateInput(context,actorInfo,selector)
            local ownsPrompt=s.visible or s.window and s.window.buffered
            if not ownsPrompt and not s.queued and not N.pursuit.pending and not s.inputClaim then return end
            local c=N.context();if not c then return end
            if s.paused then return end
            local consumed=s:ownsInput(c)
            local owns=ownsPrompt and s:active(c)or(s.queued or N.pursuit.pending)and s.claimScope==c.scope or consumed
            if not owns then return end
            local a=N.object(context)
            if not N.valid(a)then return end
            if selector and N.path(a:GetClass())~=SHACHI_SELECTOR then return end
            local read,avatar=pcall(function()return N.object(N.unwrap(actorInfo).AvatarActor)end)
            if not read then avatar=nil end
            if not N.valid(avatar)then avatar=a:GetAvatarActorFromActorInfo()end
            if not same(avatar,c.pawn)then return end
            local component=N.resolve(s.inputComponent)
            if s.visible and s.scope==c.scope and N.valid(component) and readPress(component) then
                receive(c,'native Shadow Arm activation check')
            end
            if s.gatedWindow~=s.window then
                s.gatedWindow=s.window
                N.log('QTE rejected native Shadow Arm eligibility for the local pursuit')
                if N.tracePursuitInput then N.tracePursuitInput(c,'gate','selector='..tostring(selector==true)..' consumed='..tostring(consumed))end
            end
            return false
        end
        local gate=hook(CAN,gateInput,nil,false)
        hook(EXECUTION_CAN,function(context,actorInfo) return gateInput(context,actorInfo,true) end,nil,false)
        hook(EXECUTION_CHANNEL,function()end,function(context,_,rawChannel)
            local buffered=s.window and s.window.buffered
            if not buffered and not s.inputClaim then return end
            local c=N.context()
            local component=N.object(context)
            if not c or s.paused or c.scope~=s.claimScope or not N.valid(component)
                or not same(component:GetOwner(),c.pawn) then return end
            if not buffered and not s:ownsInput(c) then return end
            local ok,channel=pcall(function()return N.text(N.unwrap(rawChannel))end)
            if ok and channel=='ShachiWeapon' then
                if s.gatedChannel~=s.window then
                    s.gatedChannel=s.window
                    N.log('QTE claimed native ShachiWeapon execution channel')
                end
                return false
            end
        end,true)
        for _,name in ipairs(INPUT_EVENTS) do
            hook(INPUT_UTILS..name,function(_,asc,input)
                if not s.visible and not s.inputClaim or N.path(N.object(input))~=INPUT then return end
                local c=N.context()
                if not c or not same(N.object(asc),c.asc) then return end
                s:ownsInput(c,true)
                if s.visible and not s.down then receive(c,'native action '..name) end
            end,function()end,true)
        end
        return gate
    end
    function s:update(c)
        self:ownsInput(c)
        if not c or not c.alive or not window.armed then
            UI:remove();self.visible=false;self.window=nil;self.down=false;return
        end
        if self.scope~=c.scope then
            self.scope=c.scope;self.input=nil;self.heldInput=nil;self.inputComponent=nil
            self.window=nil;self.down=false;self.claimScope=nil
        end
        self.paused=assert(N.find('/Script/Engine.Default__GameplayStatics')):IsGamePaused(c.pawn)
        local w=self:active(c)
        if not w then UI:remove();self.visible=false;self.window=nil;self.down=false;return end
        if w.buffered then return end
        assert(self:install(),'normal Shadow Arm activation gate unavailable')
        local input=N.resolve(self.input)
        if not input then input=resolveAction(INPUT);self.input=N.ref(input)end
        local heldInput=N.resolve(self.heldInput)
        if not heldInput then heldInput=resolveAction(HOLD);self.heldInput=N.ref(heldInput)end
        local component=assert(N.find('/Script/SGameInputSystem.Default__SGameInputUtils')):GetSGameInputComponent(c.pawn)
        assert(N.valid(component),'native input component unavailable')
        self.inputComponent=N.ref(component)
        local down=readPress(component)
        -- A press held before the choice window opens is not a new choice.
        local fresh=self.window~=w
        if fresh then self.window=w;self.down=down;self.claimScope=c.scope;self.gatedWindow=nil end
        self.visible=UI:update(c,w,input,self.paused)==true
        if not fresh and down then receive(c,'native action rising edge') end
        self.down=down
    end
    function s:fail(c,why)
        UI:remove();self.visible=false;self.window=nil
        window:closePrompt()
        if self.lastError~=tostring(why)then self.lastError=tostring(why);N.log('QTE closed without fee: '..self.lastError)end
    end
    return s
end
return M
