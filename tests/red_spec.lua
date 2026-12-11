return function(Core,Red,Bridge,cfg,Protection)
    local rows,count={},0
    local function eq(a,b) count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b)) end
    local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/'
    local HEAVY='/PBZCombatAsset/Prototypes/Abilities/Base/BP_HeavyAttack_Base.BP_HeavyAttack_Base_C'
    local TIMELINE='/Script/LegoAbility.LegoAbility:PlayTimeline'
    local ATTACK_PHASE='/MagCombatAbilities/Actions/GAAction_ActionPhase.GAAction_ActionPhase_C:Received_ActionBegin'
    local INPUT_EVENT='/Script/SGameInputSystem.AbilityInputUtils:TryActivateAbilitiesByTagAndInput'
    local INPUT='/PBZInput/InputActions/IA_Execution.IA_Execution'
    local EXEC='/SGameExecution/GA/GA_ExecutionAbilityBase.GA_ExecutionAbilityBase_C'
    local SHACHI_EXEC='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C'
    local EXEC_START=EXEC..':Play Execution'
    local SHACHI_EXEC_START=SHACHI_EXEC..':Play Execution'
    local SIMPLE_BASE='/PBZCombatAsset/Prototypes/Abilities/Base/GA_SimpleExecution_Base.GA_SimpleExecution_Base_C'
    local function path(move)
        local name='GA_Hun_SlitheringSword_'..move
        return ROOT..name..'.'..name..'_C'
    end
    local function setup(playFilledSegments)
        local c={scope='player',alive=true,now=1,pawn={},asc={},world={}}
        local function ability(name,id)
            return {GetClass=function()return path(name)end,GetAddress=function()return id end,
                GetAvatarActorFromActorInfo=function()return c.pawn end,ActivationCount=1,bIsActive=true}
        end
        local dance,attack=ability('Potential',1),ability('B',2)
        local execution=ability('Execution',3)
        function execution:GetClass() return 'GA_Hun_BEx_SlitheringSword_M_01' end
        function execution:IsA(cls) return cls==EXEC or self.shadow==true and cls==SHACHI_EXEC end
        execution['Execution Info']={Executor=c.pawn,Target={GetWorld=function()return c.world end},IsTarget=false}
        local timeline={GetFName=function()return {ToString=function()return 'Main'end}end}
        function dance:GetTimelineByName(name) eq(name,'Main');return timeline end
        local task={Timeline=timeline,SwapTimelinePlayRate=1.1,writes=0}
        function task:SetPlayRate(rate) self.rate=rate;self.SwapTimelinePlayRate=rate;self.writes=self.writes+1 end
        function attack:GetPlayTimelineTask()return task end
        local phase={GetAbility=function()return attack end,GetTimeline=function()return timeline end}
        local hooks={}
        local held={down=false,time=0}
        local component={IsHolding=function()return held.down end,GetHoldTime=function()return held.time end}
        local native={valid=function(o)return o~=nil end,path=function(o)return o end,object=function(o)return o end,
            unwrap=function(o)return o end,ref=function(o)return o end,resolve=function(o)return o end,
            sameRef=function(a,b)return a~=nil and a==b end,context=function()return c end,softSword=function()return true end,
            log=function()end,find=function(name)
                if name==path('Potential') then return name end
                if name==SHACHI_EXEC then return name end
                if name==EXEC then return name end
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
        native.forceCancelAction=function(_,a)
            if c.cancelRejected then return false end
            a.bIsActive=false
            hooks[HEAVY..':K2_OnEndAbility'](a,true)
            return true
        end
        local state=Core.new(cfg);state.scope=c.scope;state.now=c.now;state.energy=300;state.goldRuntimeReady=false
        state.window={tier=3,untilTime=2,showAt=1,redChoice={untilTime=2,showAt=1}}
        state:setLB(true)
        local window={core=state,scope=c.scope}
        local armor={}
        local red=Red.new(native,{
            grantDance=function(_,ctx,entry)
                eq(ctx,c);eq(entry.activation,dance.ActivationCount)
                if c.protectionThrow then error('protection exception')end
                if c.protectionRejected then return false end
                armor.entry=entry;return true
            end,
            endDance=function(_,entry) if armor.entry then eq(entry,armor.entry);armor.entry=nil end end
        },playFilledSegments)
        local bridge=Bridge.new(state,{activate=function(ctx,token,_,done)return red:activate(ctx,state,token,done)end})
        bridge.scope=c.scope
        function window:chooseRed(_,offer,source)
            eq(offer,state.window.redChoice)
            eq(source=='IA_Execution press' or source=='IA_Execution event',true)
            return bridge:choice(c,'red')
        end
        red:install(window,state);eq(red.ready,true)
        return c,state,bridge,hooks,dance,attack,phase,task,red,window,held,armor,execution,native
    end
    local function test(name,f)
        local ok,err=pcall(f);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err) or nil}
    end
    test('未加载的灵蛇蓝图函数局部延后，其他钩子继续安装且重试不累积回调',function()
        local _,state,_,_,_,_,_,_,_,window,_,_,_,native=setup()
        local red=Red.new(native,{})
        local registered,attempts={},0
        local unavailable=true
        RegisterHook=function(name,pre)
            if name==path('Potential')..':K2_ActivateAbility' then
                attempts=attempts+1
                if unavailable then
                    error("Was unable to register a hook with Lua function 'RegisterHook', information:\nFunctionName: "..name.."\nUFunction::Func: 0x0\nProcessInternal: 0x1234\nFUNC_Native: 0")
                end
            end
            registered[name]=pre
        end
        red:install(window,state)
        eq(red.ready,false);eq(red.executionReady,true)
        eq(type(registered[TIMELINE]),'function');eq(type(registered[EXEC_START]),'function')
        local retained=#red.callbacks
        for _=1,35 do red:install(window,state) end
        eq(#red.callbacks,retained);eq(attempts,36)
        unavailable=false
        red:install(window,state)
        eq(red.ready,true);eq(#red.callbacks,retained+1)
        eq(type(registered[path('Potential')..':K2_ActivateAbility']),'function')
    end)
    test('注册失败仍报告未知错误及原生函数异常',function()
        local _,state,_,_,_,_,_,_,_,window,_,_,_,native=setup()
        local red=Red.new(native,{})
        RegisterHook=function()error('fixture unexpected registration failure')end
        local ok,why=pcall(red.install,red,window,state)
        eq(ok,false);eq(tostring(why):find('unexpected registration failure',1,true)~=nil,true)
        RegisterHook=function(name)
            error("Was unable to register a hook with Lua function 'RegisterHook', information:\nFunctionName: "..name.."\nUFunction::Func: 0x0\nFUNC_Native: 0")
        end
        eq(pcall(red.install,red,window,state),false)
        eq(next(red.hooks),nil);eq(#red.callbacks,0)
    end)
    test('保护失败不确认剑舞，同步取消与迟到结束均不转红，取消失败有限重试',function()
        for _,failure in ipairs({'protectionRejected','protectionThrow','cancelRejected'})do
            local c,state,b,h,dance,attack,phase,task,r,w=setup()
            c.protectionRejected=true;c[failure]=true
            eq(b:choice(c,'red'),false);eq(state.mode,'purple');eq(state.selection,nil);eq(state.energy,300)
            if failure=='cancelRejected'then
                eq(r.dance.protectionFailed,true);eq(r.dance.settled,true)
                for i=1,5 do c.now=c.now+.21;r:update(c,w)end
                eq(r.dance.cancelAttempts,3)
                c.cancelRejected=false;dance.bIsActive=false;r:update(c,w)
            end
            eq(r.dance,nil)
            h[HEAVY..':K2_OnEndAbility'](dance,false);eq(state.mode,'purple')
        end
    end)
    test('真实红色桥接和保护模块组合：保护资源缺失同步取消并回滚选择',function()
        local c,state,_,_,dance,_,_,_,_,w,_,_,_,n=setup()
        local find=n.find;local oldLoad=LoadAsset
        n.find=function(name)if name:find('GE_PBZSpecialMoveInvulnerable',1,true)then return nil end;return find(name)end
        LoadAsset=function()end
        local p=Protection.new(n,{new=function()return {}end})
        local r=Red.new(n,p);local hooks={}
        RegisterHook=function(name,pre)hooks[name]=pre end
        n.forceCancelAction=function(_,a)a.bIsActive=false;hooks[HEAVY..':K2_OnEndAbility'](a,true);return true end
        function c.asc:TryActivateAbilityByClass()hooks[path('Potential')..':K2_ActivateAbility'](dance);return true end
        r:install(w,state)
        local b=Bridge.new(state,{activate=function(ctx,t,_,done)return r:activate(ctx,state,t,done)end});b.scope=c.scope
        local ok,why=pcall(function()
            eq(b:choice(c,'red'),false);eq(state.mode,'purple');eq(state.selection,nil)
            eq(dance.bIsActive,false);eq(p.dance,nil);eq(r.dance,nil)
        end)
        LoadAsset=oldLoad;assert(ok,why)
    end)
    test('保护失败且取消未成功，换世界后不保留旧剑舞阻塞新角色',function()
        local c,state,b,h,dance,attack,phase,task,r,w=setup()
        c.protectionRejected=true;c.cancelRejected=true;eq(b:choice(c,'red'),false)
        eq(r.dance~=nil,true);c.scope='new';r:update(c,w);eq(r.dance,nil)
    end)
    test('原生五连确认后保留三格，收招后开启待启动，首招加速且处决补充一次',function()
        local c,state,bridge,hooks,dance,attack,phase,task,red,window,_,armor,execution=setup()
        eq(bridge:choice(c,'red'),true);eq(state.mode,'red_dance');eq(state.energy,300)
        eq(armor.entry~=nil,true)
        hooks[ATTACK_PHASE](phase);eq(task.writes,0);eq(hooks[HEAVY..':Get Shachi Cost'](dance),nil)
        c.now=5;hooks[HEAVY..':K2_OnEndAbility'](dance,false)
        eq(armor.entry,nil)
        eq(state.mode,'red_pending');eq(state.pending,cfg.pendingSeconds)
        c.now=5.25;eq(hooks[HEAVY..':Get Shachi Cost'](attack),0);eq(state.mode,'red_pending')
        hooks[ATTACK_PHASE](phase);eq(state.mode,'red_active');eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2))
        c.asc.LocalAnimMontageInfo={AnimatingAbility=attack}
        hooks[ATTACK_PHASE](phase);red:update(c,window);eq(task.writes,1)
        c.now=11;state:advance(c.now)
        eq(state.energy,300-300*(11-5.25)/cfg.redDrainSeconds)
        local before=state.energy
        execution.shadow=true
        hooks[SHACHI_EXEC_START](execution,0);eq(state.energy,before+50)
        hooks[EXEC_START](execution,0);eq(state.energy,before+50)
        hooks[EXEC..':K2_OnEndAbility'](execution,false)
        c.now=20;state:advance(c.now);red:update(c,window)
        eq(state.mode,'purple');eq(state.energy,0);eq(task.rate,1.1);eq(task.writes,2)
    end)
    test('普通处决起手立即发放势能，排除未激活、受方和武装追击',function()
        local cues={}
        local _,state,_,hooks,_,_,_,_,red,window,_,_,execution=setup(function(first,last)cues[#cues+1]=first..':'..last end)
        eq(red.executionReady,true);window.core=nil;state.energy=50
        eq(type(hooks[EXEC..':K2_OnEndAbility']),'function')
        execution.bIsActive=false
        hooks[EXEC_START](execution,0);eq(state.energy,50)
        execution.bIsActive=true
        execution['Execution Info'].IsTarget=true
        hooks[EXEC_START](execution,0);eq(state.energy,50)
        execution['Execution Info'].IsTarget=false;execution.shadow=true
        hooks[SHACHI_EXEC_START](execution,0);eq(state.energy,50)
        eq(#cues,0)
        execution.shadow=false
        hooks[EXEC_START](execution,0);eq(state.energy,100)
        hooks[EXEC_START](execution,0);eq(state.energy,100)
        execution.ActivationCount=2
        hooks[EXEC_START](execution,0);eq(state.energy,150)
        eq(#cues,1);eq(cues[1],'1:1')
    end)
    test('五连已起手但无第五斩记录，取消后保留红色且不再充金',function()
        local c,state,bridge,hooks,dance,attack,phase,task,red,window=setup()
        eq(bridge:choice(c,'red'),true)
        eq(red.dance.lastSlash,nil)
        state.goldRuntimeReady=true
        c.now=2.5;state:advance(c.now);state:setGoldInput(true)
        c.now=2.8;hooks[ATTACK_PHASE](phase);eq(task.writes,0)
        c.now=2.9;hooks[HEAVY..':K2_OnEndAbility'](dance,true)
        eq(state.mode,'red_pending');eq(state.energy,300);eq(state.pending,2)
        eq(state.charge,0)
        state:setGoldInput(false)
        red:update(c,window)
        eq(state.mode,'red_active');eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2))
    end)
    test('第五斩之后的原生取消允许预输入攻击带着红色衔接',function()
        local c,state,bridge,hooks,dance,attack,phase,task,red,window=setup()
        local stem='B_Hun_SlitheringSword_Potential_05'
        local bullet={BulletSourceAbility=dance,BulletOwnerAvatar=c.pawn}
        local module={GetClass=function()return '/Script/PBZCombatAsset.PBZ_BulletAttackModule'end,
            Bullet=bullet,BulletData='/PBZCombatAsset/ActorData/Players/Hun/BulletData/SlitheringSword/Attack/'..stem..'.'..stem}
        eq(bridge:choice(c,'red'),true)
        bullet.BulletSourceAbility=attack;red:observeDanceBullet(module);eq(red.dance.lastSlash,nil)
        bullet.BulletSourceAbility=dance;bullet.BulletOwnerAvatar={}
        red:observeDanceBullet(module);eq(red.dance.lastSlash,nil)
        bullet.BulletOwnerAvatar=c.pawn;red:observeDanceBullet(module);eq(red.dance.lastSlash,true)
        c.now=3;hooks[ATTACK_PHASE](phase)
        eq(state.mode,'red_dance');eq(task.writes,0)
        hooks[HEAVY..':K2_OnEndAbility'](dance,true)
        eq(state.mode,'red_pending');eq(state.energy,300)
        red:update(c,window)
        eq(state.mode,'red_active');eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2))
    end)
    test('B 键接出的五连在施放期间加速，结束后进入待启动',function()
        local c,state,bridge,hooks,dance,_,_,_,red,window=setup()
        local timeline={GetFName=function()return {ToString=function()return 'Main' end}end}
        local task={Timeline=timeline,SwapTimelinePlayRate=1,writes=0}
        function task:SetPlayRate(rate) self.rate=rate;self.SwapTimelinePlayRate=rate;self.writes=self.writes+1 end
        function dance:GetPlayTimelineTask()return task end
        local phase={GetAbility=function()return dance end,GetTimeline=function()return timeline end}
        eq(bridge:choice(c,'red'),true)
        hooks[ATTACK_PHASE](phase)
        eq(task.rate,1.5*1.2);eq(task.writes,1)
        c.now=2;red:update(c,window);eq(task.writes,1);eq(state.energy,300);eq(state.mode,'red_dance')
        c.now=3;hooks[HEAVY..':K2_OnEndAbility'](dance,false)
        red:update(c,window)
        eq(task.rate,1);eq(state.mode,'red_pending');eq(state.energy,300)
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
    test('原生播放绕过反射 Hook 时，可从本地攻击任务启动红色循环',function()
        local c,state,bridge,hooks,dance,attack,_,task,red,window=setup()
        eq(bridge:choice(c,'red'),true)
        c.now=5;hooks[HEAVY..':K2_OnEndAbility'](dance,false)
        c.asc.LocalAnimMontageInfo={AnimatingAbility=attack}
        c.now=5.1;red:update(c,window)
        eq(state.mode,'red_active');eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2))
        c.now=5.6;red:update(c,window)
        eq(state.energy,300-300*.5/cfg.redDrainSeconds);eq(task.writes,1)
        attack.ActivationCount=2;task.SwapTimelinePlayRate=1.1
        c.now=5.8;red:update(c,window)
        eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2));eq(task.writes,2)
        red:clear(state);eq(task.rate,1.1);eq(task.writes,3);eq(state.mode,'purple')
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

    test('审核回归：红色费用倍率0.5应将100费用改为50',function()
        local c,state,bridge,hooks,dance,attack=setup()
        local copy={};for k,v in pairs(cfg) do copy[k]=v end
        copy.redShachiCostMultiplier=.5;state.cfg=copy;state.mode='red_active'
        local nested=0
        attack['Get Shachi Cost']=function()
            nested=nested+1
            eq(hooks[HEAVY..':Get Shachi Cost'](attack),nil)
            return 100
        end
        eq(hooks[HEAVY..':Get Shachi Cost'](attack),50);eq(nested,1)
        attack['Get Shachi Cost']=function()error('native unavailable')end
        eq(hooks[HEAVY..':Get Shachi Cost'](attack),nil)
        attack['Get Shachi Cost']=function()return 80 end
        eq(hooks[HEAVY..':Get Shachi Cost'](attack),40)
    end)
    test('暂停红转金后持防御可直接启动红色攻击和费用减免',function()
        local c,state,bridge,hooks,dance,attack=setup()
        state.mode='red_pending';state.pending=2;state.redGoldUntil=c.now+.5
        state.goldRuntimeReady=true;state:setGoldInput(true)
        eq(state:canChargeGold(),false)
        eq(state:attack('SlitheringSword',false,true),true)
        eq(hooks[HEAVY..':Get Shachi Cost'](attack),0)
    end)
    test('五连缓存失效后只重取精确类，保留取消收招的转红资格',function()
        local c,state,bridge,_,_,_,_,_,red,_,_,_,_,n=setup()
        local cached=red.danceClass
        local resolve=n.resolve;local find=n.find;local reads=0
        n.resolve=function(o)if o~=cached then return resolve(o)end end
        n.find=function(p)if p==path('Potential') then reads=reads+1 end;return find(p)end
        state.window.redOnly=true
        eq(bridge:choice(c,'red'),true);eq(state.mode,'red_dance');eq(state.energy,300)
        eq(reads,1);eq(red.danceClassScope,c.scope);eq(red.lastActivationFailure,nil)
    end)
    test('死亡或换世界后第一次转红重新核对类，不依赖旧ready状态',function()
        local c,state,bridge,_,_,_,_,_,red,_,_,_,_,n=setup()
        red.danceClassScope='previous-world'
        local find=n.find;local reads=0
        n.find=function(p)if p==path('Potential') then reads=reads+1 end;return find(p)end
        eq(bridge:choice(c,'red'),true);eq(reads,1);eq(state.energy,300)
    end)
    test('能力查询异常保留势能及选择期限，记录阶段且下次可恢复',function()
        local c,state,bridge,_,_,_,_,_,red,_,_,_,_,n=setup()
        local find=n.find;local deadline=state.window.untilTime
        n.find=function(p)
            if p=='/Script/SGameUtils.Default__AbilityUtils' then
                return {FindAbilityByClass=function()error('lookup fixture failure')end}
            end
            return find(p)
        end
        eq(bridge:choice(c,'red'),false);eq(state.energy,300);eq(state.mode,'purple')
        eq(state.window.untilTime,deadline);eq(state.selection,nil);eq(red.dance,nil)
        eq(red.lastActivationFailure:find('ability lookup',1,true)~=nil,true)
        n.find=find;eq(bridge:choice(c,'red'),true);eq(red.lastActivationFailure,nil)
    end)
    test('精确类无法取得时安全拒绝，不派发其他能力',function()
        local c,state,bridge,_,_,_,_,_,red,_,_,_,_,n=setup()
        local find=n.find;local resolve=n.resolve;local cached=red.danceClass
        n.resolve=function(o)if o~=cached then return resolve(o)end end
        n.find=function(p)if p~=path('Potential') then return find(p)end end
        eq(bridge:choice(c,'red'),false);eq(state.energy,300);eq(state.selection,nil)
        eq(red.dance,nil);eq(red.lastActivationFailure:find('class resolve',1,true)~=nil,true)
    end)
    test('紫色势能严格超过一格才给被动攻速，重复阶段不叠乘且降至一格恢复',function()
        local c,state,_,hooks,_,attack,phase,task,red,window=setup()
        state.window=nil;state.energy=100
        hooks[ATTACK_PHASE](phase);eq(task.writes,0)
        state.energy=100.01;hooks[ATTACK_PHASE](phase)
        eq(task.rate,1.1*1.2);eq(task.writes,1);eq(state.mode,'purple')
        for i=1,10 do hooks[ATTACK_PHASE](phase);red:update(c,window)end
        eq(task.writes,1)
        c.asc.LocalAnimMontageInfo=nil;state.energy=100;red:update(c,window)
        eq(task.rate,1.1);eq(task.writes,2);eq(red.speed,nil)
        state.energy=200;hooks[ATTACK_PHASE](phase);eq(task.rate,1.1*1.2)
    end)
    test('红色攻速与被动乘算，衰减跨过100时仅撤被动且补回后重算',function()
        local c,state,_,hooks,_,attack,phase,task,red,window=setup()
        state.mode='red_active';state.energy=101;state.window=nil
        hooks[ATTACK_PHASE](phase);eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2));eq(task.writes,1)
        c.now=c.now+cfg.redDrainSeconds/300*2
        red:update(c,window);eq(state.energy<100,true);eq(task.rate,1.1*cfg.redSpeedMultiplier);eq(task.writes,2)
        state.energy=150;red:update(c,window)
        eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2));eq(task.writes,3)
        state.mode='purple';red:update(c,window);eq(task.rate,1.1*1.2);eq(task.writes,4)
        state.energy=0;red:update(c,window);eq(task.rate,1.1);eq(task.writes,5)
    end)
    test('被动在转红倍率设1时仍生效，没有窗口也使用当前实战势能',function()
        local c,state,_,hooks,_,attack,phase,task,red,window=setup()
        local changed={};for k,v in pairs(state.cfg)do changed[k]=v end
        changed.redSpeedMultiplier=1;state.cfg=changed;state.mode='red_active';state.energy=200;window.core=nil
        hooks[ATTACK_PHASE](phase);eq(task.rate,1.1*1.2)
        state.energy=100;red:update(c,window);eq(task.rate,1.1);eq(red.speed,nil)
    end)
    test('被动只处理本地软剑攻击，不加速闪避处决外来动作与失败时间线',function()
        for _,kind in ipairs({'foreign','other_weapon','dodge','execution','failed'})do
            local c,state,_,hooks,_,attack,phase,task,red,window,_,_,_,n=setup()
            state.window=nil;state.energy=200
            if kind=='foreign'then attack.GetAvatarActorFromActorInfo=function()return {}end end
            if kind=='other_weapon'then n.softSword=function()return false end end
            if kind=='dodge'then attack.GetClass=function()return '/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base'end end
            if kind=='execution'then attack.GetClass=function()return 'GA_ThunderSpear_Execution'end end
            if kind=='failed'then task.Timeline.GetFName=function()return {ToString=function()return 'Failed'end}end end
            hooks[ATTACK_PHASE](phase);red:update(c,window);eq(task.writes,0)
        end
    end)
    test('被动在切刀死亡换世界与重置时归还自有速率，外部改速不覆盖',function()
        for _,kind in ipairs({'weapon','death','world','reset','foreign_rate'})do
            local c,state,_,hooks,_,attack,phase,task,red,window,_,_,_,n=setup()
            state.window=nil;state.energy=200;hooks[ATTACK_PHASE](phase);eq(task.rate,1.1*1.2)
            if kind=='weapon'then n.softSword=function()return false end end
            if kind=='death'then c.alive=false end
            if kind=='world'then c.scope='other'end
            if kind=='reset'then state:reset('test',c.scope)end
            if kind=='foreign_rate'then task.SwapTimelinePlayRate=2;task.rate=2 end
            red:update(c,window)
            if kind=='foreign_rate'then
                eq(task.rate,2);eq(task.writes,1);state.energy=100;red:update(c,window)
                red:clear(state);eq(task.rate,2);eq(task.writes,1)
            else eq(task.rate,1.1);eq(task.writes,2);eq(red.speed,nil)end
        end
    end)
    test('同能力更换时间线不写旧任务并从新原生基线计被动，换代次不写旧任务',function()
        local c,state,_,hooks,_,attack,phase,task,red,window=setup()
        state.window=nil;state.energy=200;hooks[ATTACK_PHASE](phase);eq(task.rate,1.1*1.2)
        local timeline={GetFName=function()return {ToString=function()return 'Next'end}end}
        local nextTask={Timeline=timeline,SwapTimelinePlayRate=.8,writes=0}
        function nextTask:SetPlayRate(rate)self.rate=rate;self.SwapTimelinePlayRate=rate;self.writes=self.writes+1 end
        attack.GetPlayTimelineTask=function()return nextTask end;phase.GetTimeline=function()return timeline end
        hooks[ATTACK_PHASE](phase);eq(nextTask.rate,.8*1.2);eq(task.writes,1)
        attack.ActivationCount=2;state.energy=0;red:update(c,window)
        eq(nextTask.writes,1);eq(red.speed,nil)
    end)
    test('动态加速setter写入后抛错仍登记所有权并可恢复，不重复乘当前值',function()
        local c,state,_,hooks,_,attack,phase,task,red,window=setup()
        state.window=nil;state.energy=200;hooks[ATTACK_PHASE](phase);eq(task.rate,1.1*1.2)
        local setter=task.SetPlayRate
        task.SetPlayRate=function(self,value)setter(self,value);error('after apply')end
        state.mode='red_active';hooks[ATTACK_PHASE](phase)
        eq(red.speed.cleanup,true);eq(task.rate,1.1*(cfg.redSpeedMultiplier*1.2))
        task.SetPlayRate=setter;red:update(c,window)
        eq(task.rate,1.1);eq(red.speed,nil)
    end)
    test('被动恢复setter拒绝最多三次后保留租约，不无限重写原生任务',function()
        local c,state,_,hooks,_,attack,phase,task,red,window=setup()
        state.window=nil;state.energy=200;hooks[ATTACK_PHASE](phase)
        local attempts=0
        task.SetPlayRate=function()attempts=attempts+1;error('restore refused')end
        state.energy=100
        for i=1,6 do pcall(red.update,red,c,window)end
        eq(attempts,3);eq(red.speed~=nil,true);eq(red.speed.restoreAttempts,3)
    end)
    test('灵蛇独立普通处决时间线起手在红色补50，同代次不同回调只奖励一次',function()
        local c,state,_,hooks,_,attack,phase,task,red,window,_,_,execution=setup()
        state.mode='red_active';state.energy=120;state.window=nil
        execution.GetClass=function()return '/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/ExE/GA_SimpleExecution_SlitheringSword.GA_SimpleExecution_SlitheringSword_C'end
        execution['Execution Info']=nil
        local timeline={GetFName=function()return {ToString=function()return 'SlitheringSwordSingle_1'end}end}
        hooks[TIMELINE](execution,timeline);eq(state.energy,170)
        hooks[TIMELINE](execution,timeline);eq(state.energy,170)
        execution.ActivationCount=2;hooks[TIMELINE](execution,timeline);eq(state.energy,220)
        state.energy=285;execution.ActivationCount=3;hooks[TIMELINE](execution,timeline);eq(state.energy,300)
        execution.ActivationCount=4;execution.GetAvatarActorFromActorInfo=function()return {}end
        state.energy=100;hooks[TIMELINE](execution,timeline);eq(state.energy,100)
    end)
    test('配对处决时间线兜底与PlayExecution去重，普通攻击不读处决字段',function()
        local c,state,_,hooks,_,attack,phase,task,red,window,_,_,execution=setup()
        state.mode='red_active';state.energy=120;state.window=nil
        local timeline=task.Timeline
        hooks[TIMELINE](execution,timeline);eq(state.energy,170)
        hooks[EXEC_START](execution,0);eq(state.energy,170)
        attack.IsA=function()return false end
        hooks[TIMELINE](attack,timeline);eq(state.energy,170)
    end)
    test('红色配对处决冻结衰减，重复起手与无关结束不影响，正常或取消结束均恢复',function()
        for _,cancelled in ipairs({false,true})do
            local c,state,_,hooks,_,attack,_,_,red,window,_,_,execution=setup()
            state.mode='red_active';state.energy=120;state.window=nil
            hooks[EXEC_START](execution,0);eq(state.energy,170)
            c.now=4;state:advance(c.now);eq(state.energy,170)
            hooks[EXEC_START](execution,0);eq(state.energy,170)
            hooks[EXEC..':K2_OnEndAbility'](attack,cancelled);eq(red.execution~=nil,true)
            c.now=9;hooks[EXEC..':K2_OnEndAbility'](execution,cancelled)
            eq(state.energy,170);eq(red.execution,nil);eq(state.redExecution,nil)
            c.now=10;red:update(c,window);eq(state.energy,170-300/cfg.redDrainSeconds)
        end
    end)
    test('红色独立处决精确结束恢复，回能和上限保持原规则',function()
        local c,state,_,hooks,_,_,_,_,red,window,_,_,execution=setup()
        state.mode='red_active';state.energy=285;state.window=nil
        execution.GetClass=function()return '/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/ExE/GA_SimpleExecution_SlitheringSword.GA_SimpleExecution_SlitheringSword_C'end
        execution['Execution Info']=nil
        local timeline={GetFName=function()return {ToString=function()return 'SlitheringSwordSingle_1'end}end}
        hooks[TIMELINE](execution,timeline);eq(state.energy,300)
        c.now=20;red:update(c,window);eq(state.energy,300)
        hooks[SIMPLE_BASE..':K2_OnEndAbility'](execution,false)
        eq(state.energy,300);eq(red.execution,nil)
        c.now=21;state:advance(c.now);eq(state.energy,300-300/cfg.redDrainSeconds)
    end)
    test('处决结束回调遗漏时只检查已归属实例，不补扣演出时间',function()
        for _,invalidate in ipairs({function(a)a.bIsActive=false end,
            function(a)a.ActivationCount=2 end,function(a)a.GetAvatarActorFromActorInfo=function()return {}end end,
            function(a,native)local resolve=native.resolve;native.resolve=function(ref)if ref~=a then return resolve(ref)end end end})do
            local c,state,_,hooks,_,_,_,_,red,window,_,_,execution,native=setup()
            state.mode='red_active';state.energy=120;state.window=nil
            hooks[EXEC_START](execution,0);c.now=8;red:update(c,window);eq(state.energy,170)
            invalidate(execution,native);c.now=9;red:update(c,window);eq(state.energy,170);eq(red.execution,nil)
            c.now=10;state:advance(c.now);eq(state.energy,170-300/cfg.redDrainSeconds)
        end
    end)
    test('连续处决新代次不被旧实例结束解冻，清理不残留冻结',function()
        local c,state,_,hooks,_,_,_,_,red,window,_,_,execution=setup()
        state.mode='red_active';state.energy=120;state.window=nil
        hooks[EXEC_START](execution,0);local old=red.execution
        local second={};for k,v in pairs(execution)do second[k]=v end
        second.GetAddress=function()return 4 end
        c.now=2;hooks[EXEC_START](second,0);eq(state.energy,220);eq(red.execution~=old,true)
        hooks[EXEC..':K2_OnEndAbility'](execution,false);eq(red.execution~=nil,true)
        c.now=7;state:advance(c.now);eq(state.energy,220)
        red:clear(state);eq(state.redExecution,nil);eq(red.execution,nil)
        state.mode='red_active';state.energy=300;c.now=8;state:advance(c.now)
        eq(state.energy,300-300/cfg.redDrainSeconds)
    end)
    test('处决冻结在死亡换图切刀时钟回退或重置后释放',function()
        for _,invalidate in ipairs({function(c)c.alive=false end,function(c)c.scope='other'end,
            function(_,_,native)native.softSword=function()return false end end,function(c)c.now=0 end,
            function(_,state)state:reset('load','player')end})do
            local c,state,_,hooks,_,_,_,_,red,window,_,_,execution,native=setup()
            state.mode='red_active';state.energy=120;state.window=nil
            hooks[EXEC_START](execution,0);eq(red.execution~=nil,true);eq(state.redExecution,red.execution)
            invalidate(c,state,native);red:update(c,window)
            eq(red.execution,nil);eq(state.redExecution,nil)
        end
    end)
    test('紫色回能不冻结，蓝色和外来或受方处决不建立冻结',function()
        for _,mode in ipairs({'purple','blue_active'})do
            local _,state,_,hooks,_,_,_,_,red,_,_,_,execution=setup()
            state.mode=mode;state.energy=120;state.window=nil;hooks[EXEC_START](execution,0)
            eq(state.energy,mode=='purple'and 170 or 120);eq(red.execution,nil);eq(state.redExecution,nil)
        end
        for _,invalidate in ipairs({function(a)a['Execution Info'].IsTarget=true end,
            function(a)a.GetAvatarActorFromActorInfo=function()return {}end end})do
            local _,state,_,hooks,_,_,_,_,red,_,_,_,execution=setup()
            state.mode='red_active';state.energy=120;invalidate(execution);hooks[EXEC_START](execution,0)
            eq(state.energy,120);eq(red.execution,nil);eq(state.redExecution,nil)
        end
    end)
    test('LT精确激活与既有结束Hook实际接线，不从失败时间线猜测成功',function()
        local c,state,_,hooks,_,attack,phase,task,red,window=setup()
        local starts,ends=0,0
        red.ultimate={active=true,begin=function(_,ctx,a,timeline)eq(ctx,c);eq(a,attack);eq(timeline,task.Timeline);starts=starts+1 end,
            ended=function(_,ctx,a)eq(ctx,c);eq(a,attack);ends=ends+1 end}
        red:install(window,state);eq(red.ultimateReady,true)
        hooks[path('C')..':K2_ActivateAbility'](attack);eq(starts,1)
        hooks['/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:K2_OnEndAbility'](attack,false)
        eq(ends,1)
    end)
    test('非灵蛇先安装共享处决监听，不读取或加载专属蓝图，持剑后补齐',function()
        local _,state,_,_,_,_,_,_,_,window,_,_,_,native=setup()
        local red=Red.new(native,{})
        red.ultimate={}
        local find,registered,privateReads=native.find,{},0
        native.find=function(name)
            if name:find('/Abilities/SlitheringSword/',1,true)then privateReads=privateReads+1 end
            return find(name)
        end
        RegisterHook=function(name,callback)registered[name]=callback end
        local oldLoad=LoadAsset;LoadAsset=function()error('must not force load sword before use')end
        red:install(window,state,false)
        eq(privateReads,0);eq(red.sharedReady,true);eq(red.ready,false);eq(red.ultimateReady,false)
        eq(type(registered[EXEC_START]),'function')
        eq(type(registered[EXEC..':K2_OnEndAbility']),'function')
        eq(registered[path('DA')..':K2_ActivateAbility'],nil)
        red:install(window,state,true)
        eq(red.ready,true);eq(red.ultimateReady,true);eq(red.executionReady,true)
        local retained=#red.callbacks
        red:install(window,state,false);eq(red.ready,true);eq(#red.callbacks,retained)
        LoadAsset=oldLoad
    end)
    return rows,count
end
