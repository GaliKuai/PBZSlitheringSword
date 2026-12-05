-- Original IA_Execution input, scoped to this mod's explicit target/window.
-- No key remapping, synthetic input, UObject enumeration or widget hooks.
local M={}
local INPUT='/PBZInput/InputActions/IA_Execution.IA_Execution'
local CAN='/SGameExecution/GA/GA_PerformExecutionBase.GA_PerformExecutionBase_C:K2_CanActivateAbility'
local PERFORM={
    ['/PBZCombatAsset/Prototypes/Abilities/GA_PerformShachiWeaponExecution.GA_PerformShachiWeaponExecution_C']=true,
    ['/PBZCombatAsset/Prototypes/Abilities/GA_PerformExecution.GA_PerformExecution_C']=true,
    ['/PBZCombatAsset/Prototypes/Abilities/GA_PerformSpecialAttack.GA_PerformSpecialAttack_C']=true,
}
function M.new(N,window,UI)
    local s={hooks={},callbacks={},down=false}
    local function same(a,b)return N.valid(a)and N.valid(b)and a:GetAddress()==b:GetAddress()and N.path(a)==N.path(b)end
    function s:active(c)
        local core=window.core;local w=core and core.window
        return window.armed and c and c.alive and c.scope==window.scope and w and not core.selection
            and c.now<w.untilTime and N.validTarget(c,w.target)and not self.paused and w or nil
    end
    function s:choose(c,source)
        if not self:active(c)or not self.visible or self.queued then return false end
        self.queued=true
        local ok,accepted=pcall(function()return window:choose(c)end)
        self.queued=false
        if not ok then N.log('QTE choice failed: '..tostring(accepted));return false end
        if accepted then UI:remove();self.visible=false;N.log('QTE original input accepted source='..source)end
        return accepted==true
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
        -- Suppress only competing native execution selectors while our visible
        -- window owns IA_Execution. The actual weapon execution is not blocked.
        local gate=hook(CAN,function(context)
            if not window.armed and not N.pursuit.pending then return end
            local c=N.context();if not c then return end
            local a=N.object(context)
            if not N.valid(a)or not PERFORM[N.path(a:GetClass())]or not same(a:GetAvatarActorFromActorInfo(),c.pawn)then return end
            if s.paused then return end
            local owns=s.visible and s:active(c)or s.queued or N.pursuit.pending and s.claimScope==c.scope
            if owns then return false end
        end,nil,false)
        local path='/Script/SGameInputSystem.AbilityInputUtils:TryActivateAbilitiesByTagAndInput'
        hook(path,function(_,asc,input)
            if window.armed and s.visible then
                local c=N.context();local action=N.object(input)
                if c and same(N.object(asc),c.asc)and N.path(action)==INPUT and s:active(c)then
                    s.claimScope=c.scope;s:choose(c,'native action event')
                end
            end
        end,function()end,true)
        return gate
    end
    function s:update(c)
        if self.previewWindow then
            if not c or not c.alive or c.scope~=self.previewScope or c.now>=self.previewWindow.untilTime or self:active(c)then
                UI:remove();self.previewWindow=nil
            else
                local paused=assert(N.find('/Script/Engine.Default__GameplayStatics')):IsGamePaused(c.pawn)
                UI:update(c,self.previewWindow,N.resolve(self.previewInput),paused,true)
                return -- preview never owns an input or a resource transaction
            end
        end
        if not c or not c.alive or not window.armed then
            UI:remove();self.visible=false;self.window=nil;self.down=false;return
        end
        if self.scope~=c.scope then self.scope=c.scope;self.input=nil;self.window=nil;self.down=false;self.claimScope=nil end
        if not self.input or not N.resolve(self.input)then
            local input=N.find(INPUT)
            if not input and type(LoadAsset)=='function'then input=LoadAsset(INPUT)end
            assert(N.valid(input),'native execution input unavailable');self.input=N.ref(input)
        end
        assert(self:install(),'native execution input gate unavailable')
        self.paused=assert(N.find('/Script/Engine.Default__GameplayStatics')):IsGamePaused(c.pawn)
        local w=self:active(c)
        if not w then UI:remove();self.visible=false;self.window=nil;self.down=false;return end
        local input=N.resolve(self.input)
        local component=assert(N.find('/Script/SGameInputSystem.Default__SGameInputUtils')):GetSGameInputComponent(c.pawn)
        assert(N.valid(component),'native input component unavailable')
        local down=component:IsHolding(input)==true
        -- A press held before the choice window opens is not a new choice.
        local fresh=self.window~=w
        if fresh then self.window=w;self.down=down;self.claimScope=c.scope end
        self.visible=UI:update(c,w,input,self.paused)==true
        -- Known-action getter fallback also covers native C++ input dispatch
        -- that bypasses reflection. One direct IsHolding read per active tick.
        if not fresh and down and not self.down then self:choose(c,'native action rising edge')end
        self.down=down
    end
    function s:fail(c,why)
        UI:remove();self.visible=false;self.window=nil
        self.previewWindow=nil
        if window.core and window.core.window and not window.core.selection then
            window.core.window=nil;window.note='追击QTE不可用，势能保留'
        end
        if self.lastError~=tostring(why)then self.lastError=tostring(why);N.log('QTE closed without fee: '..self.lastError)end
    end
    function s:preview(c)
        assert(c and c.alive,'preview requires a living local player')
        assert(not self:active(c)and not N.pursuit.pending,'preview cannot replace a real choice or pursuit')
        local input=N.find(INPUT)
        if not input and type(LoadAsset)=='function'then input=LoadAsset(INPUT)end
        assert(N.valid(input),'native execution input unavailable')
        self.previewInput=N.ref(input);self.previewScope=c.scope
        self.previewWindow={target=N.ref(c.pawn),untilTime=c.now+5}
        self.visible=false;N.log('QTE preview started: visual only, five seconds, no fee and no input interception')
        self:update(c)
    end
    return s
end
return M
