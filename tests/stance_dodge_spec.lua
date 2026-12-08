return function(NativeDodge)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword.GA_Hun_AdvancedDash_SlitheringSword_C'
    local function setup(options)
        options=options or{}
        local function o(name,t)local v=t or{};v.name=name;return v end
        local hooks,logs={},{}
        local pawn=o('pawn',{AttributeSetBase={Shachi={CurrentValue=50},Shachi_Max={CurrentValue=100}}})
        local c={scope='world',alive=true,now=1,pawn=pawn,asc=o('asc')}
        local a=o('dodge',{bIsActive=true,ActivationCount=1,['Invulnerable Duration']=.25,GetClass=function()return o(c.className or CLASS)end,
            GetAvatarActorFromActorInfo=function()return pawn end})
        local stock=o(options.stock or '/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/AM_Hun_Tang_Dodge_L.AM_Hun_Tang_Dodge_L')
        c.className=options.className
        local t=o('timeline',{GetOuter=function()return c.wrongOwner and o('foreign')or a end,GetFName=function()return options.timeline or 'Leftward'end,
            Actions={}})
        local action=o('montage action',{GetClass=function()return o('/Script/LegoAbility.LGAAction_PlayMontage')end,
            GetOuter=function()return t end,GetAbility=function()return a end,MontageToPlay=stock,PlayRate=1})
        for i=1,7 do t.Actions[i]={StartTime=i/1000,duration=.25,Action=i==(options.row or 5)and action or o('native'..i)}end
        local n={context=function()return c end,valid=function(x)return type(x)=='table'and x.name~=nil and not x.invalid end,
            ref=function(x)return x end,resolve=function(x)return x and not x.invalid and x or nil end,
            sameRef=function(x,y)return x==y end,object=function(x)return x end,unwrap=function(x)return type(x)=='table'and x.param and x.value or x end,
            path=function(x)return x.name end,text=function(x)return x end,log=function(x)logs[#logs+1]=x end}
        n.find=function(path)
            if options.traceHookUnavailable and path:match(':OnEvadeDamage$')then
                return o('native changed event',{GetFunctionFlags=function()return 0x400 end})
            end
            assert(not path:find('MakeSpecHandle',1,true)and not path:find('GE_Cost_',1,true),'cost API must be removed')
            if path=='/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'then
                return {GetActiveGameplayEffectTotalDuration=function(_,h)return c.effectDuration or .15 end,
                    GetActiveGameplayEffectStartTime=function()return c.extra or 0 end,
                    GetActiveGameplayEffectRemainingDuration=function(_,p,h)
                        if c.expired then return 0 end
                        return(c.effectDuration or .15)+(c.extra or 0)*(c.badReadback and 2 or 1)
                    end}
            end
            if path=='/Script/SGameUtils.Default__AbilityUtils'then
                return {ModifyActiveEffectStartTime=function(_,asc,h,extra)
                    eq(asc,c.asc);eq(h.Handle,9)
                    if extra<0 and c.rejectPerfectRestore then return end
                    c.extra=(c.extra or 0)+extra
                end}
            end
            return o('fn',{GetFunctionFlags=function()return path:find('/Script/',1,true)==1 and 0x400 or 0 end})
        end
        FName=function(x)return x end
        RegisterHook=function(path,pre,post)hooks[path:match(':([^:]+)$')]={pre,post}end
        function c.asc:BP_ApplyGameplayEffectToSelf()error('manual dodge must not apply costs')end
        function c.asc:BP_ApplyGameplayEffectSpecToSelf()error('manual dodge must not apply specs')end
        local stance={retains=function()return not c.unlocked end}
        function stance:consumeManualDodge()return not c.noManual end
        function stance:dodgeStarted(ability)eq(ability,c.expectedAbility or a);c.nativeStarts=(c.nativeStarts or 0)+1 end
        function stance:dodgeEnded(ability,activation)eq(ability,c.expectedAbility or a);eq(activation,ability.ActivationCount);c.nativeEnds=(c.nativeEnds or 0)+1 end
        local created={}
        local dodge={createStanceMontage=function(_,context,side,timing)
            eq(context,c);if c.badMontage then error('missing package')end
            c.createdTiming=timing
            created[#created+1]=side;return o('private '..side)
        end}
        local tuning=options.liveTiming and{snapshot=function()
            return {slow=c.liveSlow or .7,blendOut=c.liveBlend or .18/.7}
        end}
        local s=NativeDodge.new(n,stance,dodge,tuning,options.trace,options.pose);eq(s:install(),true);s:update(c)
        local function run(value,ability,timeline)
            local rate={param=true,value=value or 1,set=function(self,v)self.value=v end}
            hooks.PlayTimeline[1](ability or a,timeline or t,rate);c.rate=rate.value
        end
        local function finish()hooks.K2_OnEndAbility[1](a);a.bIsActive=false end
        return s,c,a,t,action,stock,run,finish,created,logs,nil,hooks
    end
    test('原生闪避活动期间执行姿态补位，原生结束恢复；姿态失败不取消闪避或撤销判定',function()
        for _,fail in ipairs({false,true})do
            local seen={}
            local pose={prepare=function()seen.prepared=true end,
                update=function(_,c,r,a)seen.updated=true;if fail then error('pose fixture failed')end end,
                release=function()seen.released=true end}
            local s,c,a,t,action,stock,run,finish=setup({pose=pose})
            s:preload(c);eq(seen.prepared,true);run();s:update(c)
            eq(seen.updated,true);eq(a.bIsActive,true);eq(s.cast.failed,nil);eq(s.nextSide,'right')
            eq(math.abs(a['Invulnerable Duration']-.25/.7)<.000001,true)
            eq(s.cast.poseDisabled,fail and true or nil)
            finish();eq(seen.released,true);eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25)
        end
    end)
    test('定点完闪观察参数按蓝图ABI解包，观察失败不撤销闪身或改变判定',function()
        local seen={}
        local trace={reset=function()end,update=function()end,presented=function(_,c,r)seen.r=r end,
            ended=function(_,c,a,g)seen.ending=g end,
            evaded=function(_,c,a,perfect)seen.perfect=perfect;if seen.fail then error('observer rejected')end end}
        local s,c,a,t,action,stock,run,finish,created,logs,_,hooks=setup({trace=trace})
        eq(s.traceReady,true);run();eq(seen.r,s.cast)
        hooks.OnEvadeDamage[1](a,nil,nil,{param=true,value=true});eq(seen.perfect,true)
        seen.fail=true;hooks.OnEvadeDamage[1](a,nil,nil,false)
        eq(seen.perfect,false);eq(s.cast.failed,nil);eq(action.MontageToPlay.name,'private left')
        eq(math.abs(a['Invulnerable Duration']-.25/.7)<.000001,true)
        finish();eq(seen.ending,1);eq(action.MontageToPlay,stock)
    end)
    test('诊断入口缺失最多五次尝试，不阻止原有闪身就绪和播放',function()
        local trace={reset=function()end,update=function()end,presented=function()end,ended=function()end}
        local s,c,a,t,action,stock,run=setup({trace=trace,traceHookUnavailable=true})
        for i=1,10 do eq(s:install(),true)end
        eq(s.traceAttempts,5);eq(s.traceReady,nil);eq(s.ready,true)
        run();eq(action.MontageToPlay.name,'private left');eq(c.rate,.7)
    end)
    test('热调速冻结本次动画与判定，下一次使用新速度，过期预加载不复用',function()
        for _,speed in ipairs({.35,1.4})do
            local s,c,a,t,action,stock,run,finish,created,logs,_,hooks=setup({liveTiming=true})
            s:preload(c);eq(#created,1)
            c.liveSlow=speed;c.liveBlend=.5;run()
            eq(#created,2);eq(c.createdTiming.slow,speed);eq(c.createdTiming.blendOut,.5)
            eq(c.rate,speed);eq(math.abs(a['Invulnerable Duration']-.25/speed)<.000001,true)
            c.liveSlow=.8;c.liveBlend=.2;run();eq(c.rate,speed)
            local perfect={name='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'}
            hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=9},perfect)
            eq(math.abs(c.extra-.15*(1/speed-1))<.000001,true)
            eq(s.cast.timing.slow,speed);eq(s.cast.timing.blendOut,.5)
            finish();eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25)
            a.bIsActive=true;a.ActivationCount=2;run()
            eq(c.rate,.8);eq(c.createdTiming.blendOut,.2);eq(action.MontageToPlay.name,'private right')
        end
    end)
    local function continuousClass(stage)
        local name='GA_Hun_AdvancedDash_Continuous_0'..stage..'_Common'
        return '/PBZCombatAsset/ActorData/Players/Hun/Abilities/Common/'..name..'.'..name..'_C'
    end
    local function continuousStock(stage)
        local name='Hun_TangBlade_Dash_F_Continuous_0'..stage..'_Montage'
        return '/HuaShira/Characters/Hero/Hero_Hun/Animation/Dash/'..name..'.'..name
    end
    test('连续02和03五方向使用各自原包第5行，替换及恢复不叠乘',function()
        for _,stage in ipairs({2,3})do
            for _,direction in ipairs({'Forward','Backward','Leftward','Rightward','NonRot'})do
                local s,c,a,t,action,stock,run,finish,created,logs,_,hooks=setup({className=continuousClass(stage),
                    timeline=direction,row=5,stock=continuousStock(stage)})
                run();run(.7)
                eq(action.MontageToPlay.name,'private left');eq(c.rate,.7);eq(#created,1)
                eq(math.abs(a['Invulnerable Duration']-.25/.7)<.000001,true)
                eq(s.nextSide,'right');eq(c.nativeStarts,1)
                local perfect={name='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'}
                hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=9},perfect)
                hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=9},perfect)
                eq(math.abs(c.extra-.15*(1/.7-1))<.000001,true)
                finish();eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25)
                eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,50)
            end
        end
    end)
    test('短间隔首段到02到03跨实例交替，迟到旧结束不还原当前动作',function()
        local s,c,a,t,action,stock,run,finish,created,logs,_,hooks=setup()
        local previous={ability=a,action=action,stock=stock}
        run();eq(action.MontageToPlay.name,'private left')
        for _,stage in ipairs({2,3})do
            c.now=c.now+.06
            local ability={name='continuous '..stage,bIsActive=true,ActivationCount=1,['Invulnerable Duration']=.25,
                GetClass=function()return{name=continuousClass(stage)}end,GetAvatarActorFromActorInfo=function()return c.pawn end}
            local timeline={name='timeline '..stage,GetOuter=function()return ability end,GetFName=function()return 'Backward'end,Actions={}}
            local original={name=continuousStock(stage)}
            local montage={name='action '..stage,GetClass=function()return{name='/Script/LegoAbility.LGAAction_PlayMontage'}end,
                GetOuter=function()return timeline end,GetAbility=function()return ability end,MontageToPlay=original}
            for i=1,5 do timeline.Actions[i]={Action=i==5 and montage or{name='native '..i}}end
            c.expectedAbility=ability
            run(1,ability,timeline)
            local side=stage==2 and'right'or'left'
            eq(montage.MontageToPlay.name,'private '..side);eq(c.rate,.7)
            eq(previous.action.MontageToPlay,previous.stock);eq(previous.ability['Invulnerable Duration'],.25)
            hooks.K2_OnEndAbility[1](previous.ability)
            eq(s.cast.ability,ability);eq(montage.MontageToPlay.name,'private '..side)
            run(.7,ability,timeline);eq(c.rate,.7);eq(math.abs(ability['Invulnerable Duration']-.25/.7)<.000001,true)
            previous={ability=ability,action=montage,stock=original}
        end
        hooks.K2_OnEndAbility[1](previous.ability)
        eq(previous.action.MontageToPlay,previous.stock);eq(previous.ability['Invulnerable Duration'],.25)
        eq(c.nativeStarts,3);eq(#created,3);eq(c.nativeEnds,1)
        c.now=c.now+2;c.expectedAbility=a;a.ActivationCount=2
        run();eq(action.MontageToPlay.name,'private right');eq(c.rate,.7);finish()
    end)
    test('连续段错段资源、首段资源、未知资源和错误动作行仍拒绝，不消费左右交替',function()
        for _,stage in ipairs({2,3})do
            for _,failure in ipairs({'otherStage','firstStage','unknown','wrongRow','wrongOwner'})do
                local source=failure=='otherStage'and continuousStock(5-stage)
                    or failure=='firstStage'and '/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/AM_Hun_Tang_Dash_F.AM_Hun_Tang_Dash_F'
                    or failure=='unknown'and continuousStock(stage)..'_unknown'or continuousStock(stage)
                local s,c,a,t,action,stock,run=setup({className=continuousClass(stage),timeline='Backward',
                    row=failure=='wrongRow'and 1 or 5,stock=source})
                c.wrongOwner=failure=='wrongOwner';run()
                eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25);eq(c.rate,1);eq(s.nextSide,'left')
            end
        end
        local s,c,a,t,action,stock,run=setup({stock=continuousStock(2)})
        run();eq(action.MontageToPlay,stock);eq(c.rate,1);eq(s.nextSide,'left')
    end)
    test('连续段滚翻保留各方向精确资源和原包动作位置',function()
        for _,stage in ipairs({2,3})do
            for _,direction in ipairs({'B','F','L','R'})do
                local name='AM_Hun_Tang_Roll_'..direction
                local s,c,a,t,action,stock,run,finish=setup({className=continuousClass(stage),timeline='Roll_'..direction,
                    row=direction=='F'and 1 or 3,stock='/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/'..name..'.'..name})
                run();eq(action.MontageToPlay.name,'private left');eq(c.rate,.7)
                finish();eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25)
            end
        end
    end)
    test('长间隔首段五方向仍使用各自资源与原动作位置',function()
        for _,row in ipairs({{'Backward',1,'AM_Hun_Tang_Dodge_B'},{'Forward',5,'AM_Hun_Tang_Dash_F'},
            {'Leftward',5,'AM_Hun_Tang_Dodge_L'},{'Rightward',5,'AM_Hun_Tang_Dodge_R'},{'NonRot',1,'Hun_Tang_Dash_BS_Montage'}})do
            local s,c,a,t,action,stock,run,finish=setup({timeline=row[1],row=row[2],
                stock='/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/'..row[3]..'.'..row[3]})
            c.now=30;run();eq(action.MontageToPlay.name,'private left');eq(c.rate,.7)
            finish();eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25)
        end
    end)
    test('恢复静默拒绝和抛错保留租约，不以残留值扩大下一代；恢复后读回才释放',function()
        for _,kind in ipairs({'silent','throw','foreign','invalid'})do
            local s,c,a,t,action,stock,run,finish=setup()
            local duration=a['Invulnerable Duration'];a['Invulnerable Duration']=nil
            setmetatable(a,{__index=function(_,k)if k=='Invulnerable Duration'then return duration end end,
                __newindex=function(o,k,v)
                    if k=='Invulnerable Duration'then
                        if c.rejectRestore and math.abs(v-.25)<.00001 then
                            if kind=='throw'then error('native restore threw')end;return
                        end
                        duration=v
                    else rawset(o,k,v)end
                end})
            run();c.rejectRestore=true
            if kind=='foreign'then duration=.8 elseif kind=='invalid'then a.invalid=true end
            finish();eq(action.MontageToPlay,stock)
            if kind=='silent'or kind=='throw'then
                eq(s.cast.invulnerable.original,.25)
                a.bIsActive=true;a.ActivationCount=2;run();eq(math.abs(duration-.25/.7)<.00001,true)
                eq(action.MontageToPlay,stock)
                c.rejectRestore=false;a.bIsActive=false;s:update(c);eq(duration,.25);eq(s.cast,nil)
            else eq(s.cast,nil);if kind=='foreign'then eq(duration,.8)end end
        end
    end)
    test('完闪扩窗读回失败回到原始起始时间，恢复被拒保留记录并重试到成功或自然过期',function()
        for _,kind in ipairs({'normal','retry','expired'})do
            local s,c,a,t,action,stock,run,finish,created,logs,_,hooks=setup();run()
            c.badReadback=true;c.rejectPerfectRestore=kind~='normal'
            local cls={name='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'}
            hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=9},cls)
            if kind=='normal'then eq(c.extra,0);eq(s.cast.perfect.restorePending,nil)
            else
                eq(s.cast.perfect.restorePending,true)
                c.rejectPerfectRestore=false;c.expired=kind=='expired';s:update(c)
                eq(s.cast.perfect.restorePending,nil);if kind=='retry'then eq(c.extra,0)end
            end
        end
    end)
    test('时长恢复持续失败最多写五次并保留原始基线，实例失效可清理',function()
        local s,c,a,t,action,stock,run,finish=setup();local duration=.25;local writes=0
        a['Invulnerable Duration']=nil
        setmetatable(a,{__index=function(_,k)if k=='Invulnerable Duration'then return duration end end,
            __newindex=function(o,k,v)
                if k=='Invulnerable Duration'then
                    if v==.25 then writes=writes+1;return end;duration=v
                else rawset(o,k,v)end
            end})
        run();finish()
        for i=1,10 do pcall(s.update,s,c)end
        eq(writes,5);eq(s.cast.invulnerable.original,.25)
        a.invalid=true;s:update(c);eq(s.cast,nil)
    end)
    test('手动闪身原生行不变，时间线放慢30%且独立无敌计时同步延长，无费用',function()
        local s,c,a,t,action,stock,run,finish,created=setup()
        local nativeRows={};for i,r in ipairs(t.Actions)do nativeRows[i]={r.StartTime,r.duration,r.Action}end
        c.pawn.AttributeSetBase.Shachi.CurrentValue=0
        s:preload(c);run();run();eq(c.rate,.7);run(.7);eq(c.rate,.7)
        eq(action.MontageToPlay.name,'private left');eq(action.PlayRate,1)
        eq(math.abs(a['Invulnerable Duration']-.25/.7)<.000001,true)
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,0);eq(s.nextSide,'right');eq(#created,1)
        for i,r in ipairs(t.Actions)do eq(r.StartTime,nativeRows[i][1]);eq(r.duration,nativeRows[i][2]);eq(r.Action,nativeRows[i][3])end
        eq(s:started(a),true);eq(c.nativeStarts,1)
        finish();eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25);eq(c.nativeEnds,1)
        a.bIsActive=true;a.ActivationCount=2;run();eq(action.MontageToPlay.name,'private right');eq(s.nextSide,'left')
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,0);finish()
    end)
    test('独立原生完闪效果仅按本次手动能力及精确类扩窗一次，其他效果不改',function()
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup();run();eq(c.rate,.7)
        local post=hooks.BP_ApplyGameplayEffectToOwner[2]
        post(a,{Handle=9},{name='foreign effect'});eq(c.extra,nil)
        local perfect={name='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'}
        post(a,{Handle=9},perfect);eq(math.abs(c.extra-.15*(1/.7-1))<.000001,true)
        post(a,{Handle=9},perfect);eq(math.abs(c.extra-.15*(1/.7-1))<.000001,true)
        finish();eq(a['Invulnerable Duration'],.25)
    end)
    test('无敌属性异常回退动画且不翻转，完闪失效或外来能力不扩窗，外部数值不覆盖恢复',function()
        local perfect={name='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'}
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup()
        a['Invulnerable Duration']=0;run();eq(action.MontageToPlay,stock);eq(s.nextSide,'left');eq(c.rate,1)
        finish();a['Invulnerable Duration']=.25;a.bIsActive=true;a.ActivationCount=2;run()
        hooks.BP_ApplyGameplayEffectToOwner[2]({name='foreign'},{Handle=9},perfect);eq(c.extra,nil)
        hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=-1},perfect);eq(c.extra,nil)
        c.scope='new';hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=9},perfect);eq(c.extra,nil)
        a['Invulnerable Duration']=.8;finish();eq(a['Invulnerable Duration'],.8)
    end)
    test('无手动按键请求或无架势时保留原版动画，不自动闪身且不注册命中或扣费钩子',function()
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup()
        c.noManual=true;run();eq(action.MontageToPlay,stock);eq(#created,0);eq(s.cast,nil)
        c.noManual=false;c.unlocked=true;run();eq(action.MontageToPlay,stock);eq(s.cast,nil)
        eq(hooks.MakeSpecHandle,nil);eq(hooks.K2_CanActivateAbility,nil)
        eq(hooks.OnEvadeDamage,nil);eq(hooks.DealDamageToAvatar,nil)
    end)
    test('素材准备失败或原蒙太奇不符不替换不翻转，失败下一施放可恢复',function()
        for _,failure in ipairs({'badMontage','changedStock'})do
            local s,c,a,t,action,stock,run,finish=setup()
            if failure=='badMontage'then c.badMontage=true else stock.name='foreign montage'end
            run();eq(action.MontageToPlay,stock);eq(s.nextSide,'left')
            eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,50)
            finish();c.badMontage=false;stock.name='/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/AM_Hun_Tang_Dodge_L.AM_Hun_Tang_Dodge_L'
            a.bIsActive=true;a.ActivationCount=2;run();eq(action.MontageToPlay.name,'private left')
        end
    end)
    test('外来时间线不改，外部修改蒙太奇后不覆盖恢复，代次结束只处理所属动作',function()
        local s,c,a,t,action,stock,run,finish=setup()
        c.wrongOwner=true;run();eq(action.MontageToPlay,stock)
        c.wrongOwner=false;run();local foreign={name='other mod'};action.MontageToPlay=foreign;finish()
        eq(action.MontageToPlay,foreign)
    end)
    test('能力失效换世界还原自有字段并重置交替，错误结束代次不还原新动作',function()
        local s,c,a,t,action,stock,run,finish=setup();run()
        a.bIsActive=false;s:update(c);eq(action.MontageToPlay,stock);eq(s.cast,nil)
        a.bIsActive=true;a.ActivationCount=2;run();eq(action.MontageToPlay.name,'private right')
        a.ActivationCount=3;finish();eq(action.MontageToPlay.name,'private right')
        c.scope='other';s:update(c);eq(action.MontageToPlay,stock);eq(s.nextSide,'left')
    end)
    return rows,count
end
