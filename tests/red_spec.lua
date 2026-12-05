return function(Core,Red,Bridge,cfg)
    local rows,count={},0
    local function eq(a,b) count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b)) end
    local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/'
    local HEAVY='/PBZCombatAsset/Prototypes/Abilities/Base/BP_HeavyAttack_Base.BP_HeavyAttack_Base_C'
    local TIMELINE='/Script/LegoAbility.LegoAbility:PlayTimeline'
    local INPUT_EVENT='/Script/SGameInputSystem.AbilityInputUtils:TryActivateAbilitiesByTagAndInput'
    local INPUT='/PBZInput/InputActions/IA_Execution.IA_Execution'
    local EXEC='/SGameExecution/GA/GA_ExecutionAbilityBase.GA_ExecutionAbilityBase_C:K2_OnEndAbility'
    local function path(move)
        local name='GA_Hun_SlitheringSword_'..move
        return ROOT..name..'.'..name..'_C'
    end
    local function setup()
        local c={scope='player',alive=true,now=1,pawn={},asc={}}
        local function ability(name,id)
            return {GetClass=function()return path(name)end,GetAddress=function()return id end,
                GetAvatarActorFromActorInfo=function()return c.pawn end,ActivationCount=1,bIsActive=true}
        end
        local dance,attack=ability('Potential',1),ability('B',2)
        local timeline={GetFName=function()return {ToString=function()return 'Main'end}end}
        function dance:GetTimelineByName(name) eq(name,'Main');return timeline end
        local rate={value=1,set=function(self,value)self.value=value end}
        local hooks={}
        local held={down=false,time=0}
        local component={IsHolding=function()return held.down end,GetHoldTime=function()return held.time end}
        local native={valid=function(o)return o~=nil end,path=function(o)return o end,object=function(o)return o end,
            unwrap=function(o)return o==rate and rate.value or o end,ref=function(o)return o end,resolve=function(o)return o end,
            sameRef=function(a,b)return a~=nil and a==b end,context=function()return c end,softSword=function()return true end,
            log=function()end,find=function(name)
                if name==path('Potential') then return name end
                if name=='/Script/SGameUtils.Default__AbilityUtils' then
                    return {FindAbilityByClass=function()return {Handle=1}end}
                end
                if name=='/Script/Engine.Default__GameplayStatics' then
                    return {IsGamePaused=function()return false end}
                end
                if name=='/Script/SGameInputSystem.Default__SGameInputUtils' then
                    return {GetSGameInputComponent=function()return component end}
                end
                return {GetFunctionFlags=function()
                    return (name==TIMELINE or name:find('AbilityInputUtils:',1,true)) and 0x400 or 0
                end}
            end}
        RegisterHook=function(name,pre)hooks[name]=pre end
        function c.asc:TryActivateAbilityByClass(cls)
            eq(cls,path('Potential'))
            hooks[path('Potential')..':K2_ActivateAbility'](dance)
            return true
        end
        local state=Core.new(cfg);state.scope=c.scope;state.now=c.now;state.energy=300;state.goldRuntimeReady=false
        state.window={tier=3,untilTime=2,showAt=1,redChoice={untilTime=2,showAt=1}}
        state:setLB(true)
        local window={core=state,scope=c.scope}
        local armor={}
        local red=Red.new(native,{
            grantDance=function(_,ctx,entry) eq(ctx,c);eq(entry.activation,dance.ActivationCount);armor.entry=entry end,
            endDance=function(_,entry) if armor.entry then eq(entry,armor.entry);armor.entry=nil end end
        })
        local bridge=Bridge.new(state,{activate=function(ctx,token,_,done)return red:activate(ctx,state,token,done)end})
        bridge.scope=c.scope
        function window:chooseRed(_,offer,source)
            eq(offer,state.window.redChoice)
            eq(source=='IA_Execution press' or source=='IA_Execution event',true)
            return bridge:choice(c,'red')
        end
        red:install(window);eq(red.ready,true)
        return c,state,bridge,hooks,dance,attack,timeline,rate,red,window,held,armor
    end
    local function test(name,f)
        local ok,err=pcall(f);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err) or nil}
    end
    test('原生五连确认后保留三格，收招后开启待启动，首招加速且处决补充一次',function()
        local c,state,bridge,hooks,dance,attack,timeline,rate,_,_,_,armor=setup()
        eq(bridge:choice(c,'red'),true);eq(state.mode,'red_dance');eq(state.energy,300)
        eq(armor.entry~=nil,true)
        eq(rate.value,1);eq(hooks[HEAVY..':Get Shachi Cost'](dance),nil)
        c.now=5;hooks[HEAVY..':K2_OnEndAbility'](dance,false)
        eq(armor.entry,nil)
        eq(state.mode,'red_pending');eq(state.pending,cfg.pendingSeconds)
        c.now=5.25;eq(hooks[HEAVY..':Get Shachi Cost'](attack),0);eq(state.mode,'red_pending')
        hooks[TIMELINE](attack,timeline,rate);eq(state.mode,'red_active');eq(rate.value,cfg.redSpeedMultiplier)
        c.now=11;state:advance(c.now)
        local before=state.energy
        hooks[EXEC](attack,true);eq(state.energy,before)
        hooks[EXEC](attack,false);eq(state.energy,before+30)
        hooks[EXEC](attack,false);eq(state.energy,before+30)
    end)
    test('五连取消后返回紫色并保留三格',function()
        local c,state,bridge,hooks,dance=setup()
        eq(bridge:choice(c,'red'),true)
        c.now=2;hooks[HEAVY..':K2_OnEndAbility'](dance,true)
        eq(state.mode,'purple');eq(state.energy,300);eq(state.pending,0)
    end)
    test('旧代次结束不影响五连，原生失败时间线结束时不转红',function()
        local c,state,bridge,hooks,dance=setup()
        eq(bridge:choice(c,'red'),true)
        dance.ActivationCount=2
        hooks[HEAVY..':K2_OnEndAbility'](dance,false)
        eq(state.mode,'red_dance')
        dance.ActivationCount=1
        local failed={GetFName=function()return {ToString=function()return 'Failed'end}end}
        hooks[TIMELINE](dance,failed)
        hooks[HEAVY..':K2_OnEndAbility'](dance,false)
        eq(state.mode,'purple');eq(state.energy,300)
    end)
    test('原生处决派生按键接入转红，忽略窗口前一直按住的按键',function()
        for _,heldBeforePerfect in ipairs({false,true}) do
            local c,state,_,hooks,_,_,_,_,red,window,held=setup()
            held.down=heldBeforePerfect;held.time=heldBeforePerfect and .75 or 0
            red:update(c,window)
            eq(state.mode,'purple')
            if heldBeforePerfect then
                held.down=false;c.now=1.1;red:update(c,window)
                held.down=true;held.time=.02;c.now=1.4
            else
                hooks[INPUT_EVENT](nil,c.asc,'/PBZInput/InputActions/IA_AttackL_Hold.IA_AttackL_Hold')
                hooks[INPUT_EVENT](nil,{},INPUT)
                eq(state.window.redChoice.input,nil)
                hooks[INPUT_EVENT](nil,c.asc,INPUT)
            end
            red:update(c,window);eq(state.mode,'red_dance')
            eq(state.energy,300)
        end
    end)
    return rows,count
end
