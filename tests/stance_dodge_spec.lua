return function(NativeDodge)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword.GA_Hun_AdvancedDash_SlitheringSword_C'
    local function setup()
        local function o(name,t)local v=t or{};v.name=name;return v end
        local hooks,logs={},{}
        local pawn=o('pawn',{AttributeSetBase={Shachi={CurrentValue=50},Shachi_Max={CurrentValue=100}}})
        local c={scope='world',alive=true,now=1,pawn=pawn,asc=o('asc')}
        local a=o('dodge',{bIsActive=true,ActivationCount=1,GetClass=function()return o(CLASS)end,
            GetAvatarActorFromActorInfo=function()return pawn end})
        local stock=o('/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/AM_Hun_Tang_Dodge_L.AM_Hun_Tang_Dodge_L')
        local t=o('timeline',{GetOuter=function()return c.wrongOwner and o('foreign')or a end,GetFName=function()return 'Leftward'end,
            Actions={}})
        local action=o('montage action',{GetClass=function()return o('/Script/LegoAbility.LGAAction_PlayMontage')end,
            GetOuter=function()return t end,GetAbility=function()return a end,MontageToPlay=stock,PlayRate=1})
        for i=1,7 do t.Actions[i]={StartTime=i/1000,duration=.25,Action=i==5 and action or o('native'..i)}end
        local function mod(address)return{Attribute={AttributeName='Shachi'},GetStructAddress=function()return address end,
            ModifierMagnitude={ScalableFloatMagnitude={Value=0,Curve={}}}}end
        local source=o('defaults',{Modifiers={mod(1)},GEComponents={}})
        local cls=o('cost class',{GetCDO=function()return source end})
        local n={context=function()return c end,valid=function(x)return type(x)=='table'and x.name~=nil and not x.invalid end,
            ref=function(x)return x end,resolve=function(x)return x and not x.invalid and x or nil end,
            sameRef=function(x,y)return x==y end,object=function(x)return x end,unwrap=function(x)return x end,
            path=function(x)return x.name end,text=function(x)return x end,log=function(x)logs[#logs+1]=x end}
        local gas=o('gas')
        function gas:MakeSpecHandle(effect,instigator,causer,level)
            eq(instigator,pawn);eq(causer,pawn);eq(level,1)
            if c.noSpecHook then return{}end
            local spec={effect=effect,type=function()return c.lossySpec and 'table'or'UScriptStruct'end}
            if c.foreignSpecFirst then
                hooks.MakeSpecHandle[2](self,spec,source,instigator,causer)
                eq(c.asc.calls,nil)
            end
            hooks.MakeSpecHandle[2](self,spec,effect,instigator,causer)
            spec.expired=true
            return{} -- returned Lua table cannot carry unreflected native Data
        end
        function gas:GetGameplayEffectFromSpecHandle(spec)return c.wrongSpec and source or spec.effect end
        function gas:GetDurationPolicyFromGameplayEffectSpecHandle(spec)return c.wrongPolicy and 2 or spec.effect.DurationPolicy end
        n.find=function(path)
            if path:find('GE_Cost_',1,true)then return cls end
            if path=='/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'then return gas end
            return o('fn',{GetFunctionFlags=function()return path:find('/Script/',1,true)==1 and 0x400 or 0 end})
        end
        StaticConstructObject=function(_,outer)return o('cost instance',{GetOuter=function()return outer end,
            Modifiers={mod(2)},GEComponents={}})end
        FName=function(x)return x end;EObjectFlags={RF_Transient=1}
        RegisterHook=function(path,pre,post)hooks[path:match(':([^:]+)$')]={pre,post}end
        function c.asc:MakeEffectContext()return{}end
        function c.asc:BP_ApplyGameplayEffectToSelf(effect)
            -- This reflected API accepts a UClass, never an edited instance.
            assert(effect==cls,'effect instance passed to class-only API')
        end
        function c.asc:BP_ApplyGameplayEffectSpecToSelf(spec)
            eq(spec:type(),'UScriptStruct')
            eq(spec.expired,nil)
            local effect=spec.effect
            local delta=effect.Modifiers[1].ModifierMagnitude.ScalableFloatMagnitude.Value
            self.calls=(self.calls or 0)+1
            if c.rejectCost then return end
            if c.partialCost and delta<0 then delta=-2 end
            pawn.AttributeSetBase.Shachi.CurrentValue=pawn.AttributeSetBase.Shachi.CurrentValue+delta
            if c.failAfterPayment and delta<0 then error('native effect callback failed after applying cost')end
        end
        local stance={retains=function()return not c.unlocked end}
        function stance:dodgeStarted(ability)eq(ability,a);c.nativeStarts=(c.nativeStarts or 0)+1 end
        local created={}
        local dodge={createStanceMontage=function(_,context,side)
            eq(context,c);if c.badMontage then error('missing package')end
            created[#created+1]=side;return o('private '..side)
        end}
        local s=NativeDodge.new(n,stance,dodge);eq(s:install(),true);s:prepare(c)
        local function run()return hooks.PlayTimeline[1](a,t)end
        local function finish()hooks.K2_OnEndAbility[1](a);a.bIsActive=false end
        return s,c,a,t,action,stock,run,finish,created,logs,source,hooks
    end
    test('原生普通闪避只替换唯一蒙太奇，窗口/无敌行和速率逐值保持，每次扣5%',function()
        local s,c,a,t,action,stock,run,finish,created,logs,source=setup()
        local nativeRows={};for i,r in ipairs(t.Actions)do nativeRows[i]={r.StartTime,r.duration,r.Action}end
        s:preload(c);eq(s:started(a),true);run();run()
        eq(action.MontageToPlay.name,'private left');eq(action.PlayRate,1);eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,45)
        eq(c.asc.calls,1);eq(s.nextSide,'right');eq(created[1],'left');eq(#created,1)
        for i,r in ipairs(t.Actions)do eq(r.StartTime,nativeRows[i][1]);eq(r.duration,nativeRows[i][2]);eq(r.Action,nativeRows[i][3])end
        eq(source.Modifiers[1].ModifierMagnitude.ScalableFloatMagnitude.Value,0)
        finish();eq(action.MontageToPlay,stock)
        a.bIsActive=true;a.ActivationCount=2;s:started(a);run();eq(action.MontageToPlay.name,'private right');eq(s.nextSide,'left')
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,40);finish()
    end)
    test('足额边界与零余额不改变原生GAS资源，动画准备失败不扣费不翻转',function()
        local s,c,a,t,action,stock,run,finish=setup()
        c.pawn.AttributeSetBase.Shachi.CurrentValue=4.99;eq(s:affordable(c),false)
        c.pawn.AttributeSetBase.Shachi.CurrentValue=5;eq(s:affordable(c),true)
        c.badMontage=true;s:started(a);run();eq(action.MontageToPlay,stock);eq(c.asc.calls,nil);eq(s.nextSide,'left')
        finish();c.badMontage=false;a.bIsActive=true;a.ActivationCount=2;s:started(a);run()
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,0);eq(s.nextSide,'right')
    end)
    test('外来玩家或共享时间线不修改；外部蒙太奇变化不得覆盖，下一施放重准备',function()
        local s,c,a,t,action,stock,run,finish=setup();s:started(a)
        c.wrongOwner=true;run();eq(action.MontageToPlay,stock);eq(c.asc.calls,nil)
        c.wrongOwner=false;run();local foreign={name='other mod'};action.MontageToPlay=foreign;finish();eq(action.MontageToPlay,foreign)
        a.bIsActive=true;a.ActivationCount=2;s:started(a);run();eq(action.MontageToPlay,foreign);eq(c.asc.calls,1)
    end)
    test('费用拒绝/部分扣量会还原蒙太奇并退实际扣量，左右不推进',function()
        for _,flag in ipairs({'rejectCost','partialCost'})do
            local s,c,a,t,action,stock,run,finish,created,logs=setup()
            c[flag]=true;s:started(a);run();eq(action.MontageToPlay,stock);eq(s.nextSide,'left')
            eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,50);eq(#logs>0,true)
        end
    end)
    test('能力终止/失效/换世界恢复自有修改且重置交替，不同施放代次结束不抢新动作',function()
        local s,c,a,t,action,stock,run,finish=setup();s:started(a);run()
        a.bIsActive=false;s:update(c);eq(action.MontageToPlay,stock);eq(s.cast,nil)
        a.bIsActive=true;a.ActivationCount=2;s:started(a);run();eq(action.MontageToPlay.name,'private right')
        a.ActivationCount=3;finish();eq(action.MontageToPlay.name,'private right')
        c.scope='other';s:update(c);eq(action.MontageToPlay,stock);eq(s.nextSide,'left');eq(s.cost,nil)
    end)
    test('原生资格入口同时检查5%余额，其他玩家/非B架势保持原资格结果',function()
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup()
        c.pawn.AttributeSetBase.Shachi.CurrentValue=4.9
        eq(hooks.K2_CanActivateAbility[1](a,{AvatarActor=c.pawn}),false)
        c.unlocked=true;eq(hooks.K2_CanActivateAbility[1](a,{AvatarActor=c.pawn}),nil)
        c.unlocked=false;c.pawn.AttributeSetBase.Shachi.CurrentValue=5
        eq(hooks.K2_CanActivateAbility[1](a,{AvatarActor=c.pawn}),nil)
    end)
    test('原生时间线先于蓝图激活后置回调时也接管，同次后置回调不重复扣费或翻转',function()
        local s,c,a,t,action,stock,run,finish,created=setup()
        s:preload(c)
        -- K2_ActivateAbility executes the Blueprint graph, including the native
        -- PlayTimeline call, before UE4SS invokes its script hook callback.
        run()
        eq(action.MontageToPlay.name,'private left');eq(c.asc.calls,1)
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,45);eq(s.nextSide,'right');eq(c.nativeStarts,1)
        eq(s:started(a),true);run();eq(c.asc.calls,1);eq(s.nextSide,'right');eq(c.nativeStarts,1)
        finish();a.bIsActive=true;a.ActivationCount=2;run()
        eq(action.MontageToPlay.name,'private right');eq(c.asc.calls,2);eq(s.nextSide,'left')
    end)
    test('私有效果经原生Spec即时扣费，外来MakeSpec调用不消费自己的请求，原生返回后不保留Spec',function()
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup()
        c.foreignSpecFirst=true;run()
        eq(action.MontageToPlay.name,'private left');eq(c.asc.calls,1);eq(s.pendingCost,nil)
        hooks.MakeSpecHandle[2](nil,{},source,c.pawn,c.pawn);eq(c.asc.calls,1)
        eq(source.Modifiers[1].ModifierMagnitude.ScalableFloatMagnitude.Value,0)
    end)
    test('Spec回调缺失或丢失原生存储、效果身份和期限不符时不收费并还原原动画',function()
        for _,flag in ipairs({'noSpecHook','lossySpec','wrongSpec','wrongPolicy'})do
            local s,c,a,t,action,stock,run=setup();c[flag]=true;run()
            eq(action.MontageToPlay,stock);eq(c.asc.calls,nil);eq(s.nextSide,'left')
            eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,50);eq(s.pendingCost,nil)
        end
    end)
    test('Spec应用后异常按观察扣量退款，恰好5%余额晚到激活回调不再次收费或失败',function()
        local s,c,a,t,action,stock,run=setup();c.failAfterPayment=true;run()
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,50);eq(c.asc.calls,2)
        eq(action.MontageToPlay,stock);eq(s.nextSide,'left');eq(s.pendingCost,nil)
        local s2,c2,a2,t2,act2,stock2,run2=setup();c2.pawn.AttributeSetBase.Shachi.CurrentValue=5
        run2();eq(c2.pawn.AttributeSetBase.Shachi.CurrentValue,0);eq(s2:started(a2),true)
        eq(c2.asc.calls,1);eq(s2.nextSide,'right')
    end)
    return rows,count
end
