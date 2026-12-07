return function(Gold,Core,cfg)
    local rows,count={},0
    local function eq(actual,expected)
        count=count+1
        assert(actual==expected,tostring(actual)..' ~= '..tostring(expected))
    end
    local function test(name,fn)
        local ok,err=pcall(fn)
        rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err) or nil}
    end
    local function setup(mode,mapStyle)
        local hooks,logs,cues={},{},{}
        local modulePath='/Script/SGameCombatSystem.BulletModuleBase:'
        local passive='/PBZCombatAsset/Prototypes/Abilities/GA_CommonUtilitiesPassive.GA_CommonUtilitiesPassive_C'
        local taken=passive..':OnTaken'
        local receive='/Script/SGameAI.SGameTransitionHandlerProxy:OnSelfGameplayEvent'
        local eventTag={TagName='GameplayEvent.Damage.Precalculation'}
        local normalCause={TagName='Damage.Cause.Attack'}
        local c={alive=true,scope='world',now=1,pawn={},world={},asc={}}
        local receiver={}
        local owner={bIsActive=true,GetClass=function()return {path=passive}end,
            GetAvatarActorFromActorInfo=function()return c.pawn end}
        local source={ActivationCount=2,GetAvatarActorFromActorInfo=function()return c.pawn end,
            GetClass=function()return {path='YanYueDao_C'}end}
        local task={EventReceived={
            Add=function(_,listener,method) assert(listener==receiver and method=='OnSelfGameplayEvent') end,
            Remove=function()end,
            Broadcast=function(_,event) hooks[receive].pre(receiver,event) end,
        },ReadyForActivation=function()end,EndTask=function()end}
        local data={}
        local bullet={BulletOwnerAvatar=c.pawn,BulletSourceAbility=source,GetAddress=function(self)return self end}
        local module={Bullet=bullet,BulletData=data,GetClass=function()
            return {path='/Script/PBZCombatAsset.PBZ_BulletAttackModule'}
        end,GetAddress=function(self)return self end,IsA=function()return true end}
        local function target()
            return {GetWorld=function()return c.world end}
        end
        local n={
            context=function()return c end,valid=function(o)return type(o)=='table' end,
            unwrap=function(o)return type(o)=='table' and o.get and o:get() or o end,
            object=function(o)return o end,ref=function(o)return o end,
            sameRef=function(a,b)return a~=nil and a==b end,resolve=function(o)return o end,
            path=function(o)return o.path end,text=function(t)return t end,
            log=function(message)
                assert(not message:find('hook failed',1,true),message)
                logs[#logs+1]=message
            end,
            find=function(path)
                if path=='/Script/SGameAI.Default__SGameTransitionHandlerProxy' then return receiver end
                if path=='/Script/SGameUtils.Default__AbilityUtils' then
                    return {FindAbilityByClass=function(_,asc,cls)assert(asc==c.asc and cls.path==passive);return {Handle=1}end}
                end
                if path=='/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary' then
                    return {GetGameplayAbilityFromSpecHandle=function()return owner end}
                end
                if path=='/Script/GameplayAbilities.Default__AbilityTask_WaitGameplayEvent' then
                    return {WaitGameplayEvent=function(_,ability,tag,pawn,once,exact)
                        assert(ability==owner and tag.TagName==eventTag.TagName and pawn==c.pawn and not once and exact)
                        return task
                    end}
                end
                if path==passive then return {path=passive} end
                if path:find(':HasMatchingTag',1,true) then return function(b)return b.excluded end end
                if path:find(':GetDamageCause',1,true) then return function(d)return d.cause end end
                if path:find('Default__KismetSystemLibrary',1,true) then
                    return {DoesImplementInterface=function()return true end}
                end
                return {GetFunctionFlags=function()return path:sub(1,8)=='/Script/' and 0x400 or 0 end}
            end,
        }
        FName=function(name)return name end
        RegisterHook=function(path,pre,post)hooks[path]={pre=pre,post=post}end
        local state=Core.new(cfg)
        state:reset('test',c.scope)
        state.now=c.now;state.mode=mode or 'blue_pending';state.energy=300
        state.boundWeapon='Other';state.pending=cfg.bluePendingSeconds
        local live=Core.new(cfg)
        local window={core=mode and state or nil}
        local blue={binding=mode=='blue_active' and {} or nil}
        function blue:activeState()
            if not mode and state.mode=='blue_pending' or self.binding and state.mode=='blue_active' then return state end
        end
        function blue:damageMultipliers()
            local hp,shachi=state:blueMultipliers('Other',false)
            return hp,shachi,self.binding,'attack'
        end
        local gold=Gold.new(n,live,window,blue,nil,function(cue)cues[#cues+1]=cue end)
        gold:install()
        gold:sync(c)
        gold:update(c)
        eq(gold.ready,true)
        local h={gold=gold,blue=blue,c=c,state=state,window=window,target=target,bullet=bullet,data=data,logs=logs,cues=cues}
        function h:guard(held)
            gold:guard(c,held)
        end
        function h:charge()
            self:guard(true)
            c.now=c.now+cfg.goldChargeSeconds+.001
            gold:update(c)
        end
        local function map(values)
            if mapStyle=='ForEach' then
                return {ForEach=function(_,visit)
                    for name,value in pairs(values) do
                        visit({get=function()return {TagName='Damage.Attack.Target.'..name}end},
                            {get=function()return value end})
                    end
                end}
            end
            local result={}
            for name,value in pairs(values) do result['Damage.Attack.Target.'..name]=value end
            return result
        end
        function h:scale(enemy,shachiOnly,cause)
            local values={PhysicalDamage=shachiOnly and 0 or 10,ElementDamage=c.elementDamage or 0,AngerDamage=5}
            local payload={
                DamageSource=module,TargetActor=enemy,DamageCause=cause or normalCause,
                GetClass=function()return {path='/Script/SGameAttributes.DamagePreCalculationPayload'}end,
                GetDamageSourceOwner=function()return bullet.BulletOwnerAvatar end,
                GetModifiedAttackData=function()
                    -- Lua receives a copy, as the original attack getter did.
                    return map({PhysicalDamage=values.PhysicalDamage,ElementDamage=values.ElementDamage,
                        AngerDamage=values.AngerDamage})
                end,
                ApplyModify=function(_,tag,op,multiplier,add,children)
                    assert((op==1 or op==3)and not add and not children)
                    local channel=tag.TagName:match('([^.]+)$')
                    if c.reenter and op==1 then task.EventReceived:Broadcast({EventTag=eventTag,OptionalObject=h.payload})end
                    if op==3 then
                        if not c.rejectRollback then values[channel]=multiplier end
                    else
                        if c.rejectChannel==channel then return end
                        values[channel]=values[channel]*multiplier
                        if c.throwChannel==channel then error('native mutation then throw')end
                    end
                end,
            }
            self.payload=payload
            local event={EventTag=eventTag,OptionalObject=payload}
            if not c.singleNotice then task.EventReceived:Broadcast(event)end
            task.EventReceived:Broadcast(event)
            self.attackData=values
            return values.PhysicalDamage,values.AngerDamage
        end
        function h:settle(enemy,hp,shachi,cause,unscaled)
            local function entry(value) return {get=function()return value end} end
            local payload={
                DamageSource=module,TargetActor=enemy,DamageCause=cause or normalCause,
                GetClass=function()return {path='/Script/SGameAttributes.DamageTakenPayload'} end,
                GetDamageSourceOwner=function()return bullet.BulletOwnerAvatar end,
                GetAttackData=function()
                    return map(unscaled and {PhysicalDamage=10,ElementDamage=0,AngerDamage=5} or self.attackData)
                end,
                GetDamageData=function()
                    return {
                        [entry({TagName='Damage.Damage.Target.GeneralDamage.Physical'})]=entry(hp),
                        [entry({TagName='Damage.Damage.Target.AngerDamage'})]=entry(shachi),
                    }
                end,
            }
            hooks[taken].pre({GetAvatarActorFromActorInfo=function()return enemy end},{OptionalObject=payload})
        end
        function h:hit(enemy,apply,shachiOnly,cause)
            local hp,shachi=self:scale(enemy,shachiOnly,cause)
            if apply then
                self:settle(enemy,hp,shachi,cause)
            end
            return hp,shachi
        end
        function h:newLifetime()
            hooks[modulePath..'OnBulletReactivated'].post(module)
        end
        return h
    end
    test('金蓝伤害单通道失败回滚全部自有修改，同payload重复与同步重入不叠乘',function()
        for _,mode in ipairs({'red_dance','blue_active'})do
            for _,channel in ipairs({'PhysicalDamage','ElementDamage','AngerDamage'})do
                for _,single in ipairs({true,false})do
                    local h=setup(mode);if mode=='red_dance'then h:charge();h:guard(false)end
                    h.c.elementDamage=7
                    h.c.rejectChannel=channel;h.c.singleNotice=single;h.c.reenter=true
                    local enemy=h.target();local hp,shachi=h:scale(enemy)
                    eq(hp,10);eq(shachi,5);eq(h.attackData.ElementDamage,7);h:settle(enemy,hp,shachi)
                    eq(h.state.energy,300);eq(h.gold.damageBlocked,nil)
                end
            end
        end
    end)
    test('写后异常可回滚，回滚被拒则封闭倍率入口并结算实际残留金色加成',function()
        for _,rollbackRejected in ipairs({false,true})do
            local h=setup('red_dance');h:charge();h:guard(false)
            h.c.throwChannel='PhysicalDamage';h.c.rejectRollback=rollbackRejected
            local enemy=h.target();local hp,shachi=h:scale(enemy)
            eq(hp,rollbackRejected and 30 or 10);eq(shachi,5)
            h:settle(enemy,hp,shachi);eq(h.state.energy,rollbackRejected and 200 or 300)
            if rollbackRejected then
                eq(h.gold.damageBlocked,true);eq(h:scale(h.target()),10)
            end
        end
    end)
    test('跨武器按住原生防御充满后松开转金，架势锁定不替代实际输入',function()
        local h=setup()
        h.state:setLB(true)
        h.state.locked=true
        h.c.now=h.c.now+cfg.goldChargeSeconds+.001;h.gold:update(h.c)
        eq(h.state.charge,0)
        h:charge()
        eq(h.state.mode,'blue_pending');eq(h.state.charge,1)
        h.state:setLB(false)
        eq(h.state.mode,'blue_pending')
        h:guard(false)
        eq(h.gold:activeState(),h.state);eq(h.state.mode,'gold')
        h.state:switchWeapon('Other')
        eq(h.state.mode,'gold')
        h.c.now=h.c.now+cfg.goldActiveSeconds+.01;h.gold:update(h.c)
        eq(h.state.mode,'purple');eq(h.state.energy,0)
    end)
    test('五连起手立即可充金，原生收招不覆盖已转金',function()
        local h=setup('red_dance')
        h:charge();eq(h.state.charge,1);eq(h.state.mode,'red_dance')
        h:guard(false)
        eq(h.state.mode,'gold');eq(h.state:finishDance(true),false);eq(h.state.mode,'gold')
    end)
    test('五连期间的充金进度接到收招后，半秒内松开转金',function()
        local h=setup('red_dance')
        h.c.now=h.c.now+3;h.gold:update(h.c)
        h:guard(true)
        h.c.now=h.c.now+cfg.goldChargeSeconds*.5;h.gold:update(h.c)
        local progress=h.state.charge
        eq(progress>0 and progress<1,true)
        eq(h.state:finishDance(true),true)
        eq(h.state.mode,'red_pending');eq(h.state.pending,2);eq(h.state.charge,progress)
        h.c.now=h.c.now+cfg.goldChargeSeconds*.5+.001;h.gold:update(h.c)
        eq(h.state.pending,2);eq(h.state.charge,1)
        h:guard(false);eq(h.state.mode,'gold')
        eq(table.concat(h.cues,','),'3,4')
    end)
    test('每次实际开始充金只响音3，成功松开才响音4，金色消费静音',function()
        local h=setup()
        h.state.energy=200
        h:guard(true);eq(#h.cues,0)
        h.state.energy=300
        h.gold:update(h.c);h.gold:update(h.c)
        eq(table.concat(h.cues,','),'3')
        h:guard(false);eq(table.concat(h.cues,','),'3')
        h:charge();eq(h.state.charge,1);eq(table.concat(h.cues,','),'3,3')
        h:guard(false);h:guard(false);h.gold:update(h.c)
        eq(h.state.mode,'gold');eq(table.concat(h.cues,','),'3,3,4')
        h:hit(h.target(),true);eq(h.state.energy,200)
        eq(table.concat(h.cues,','),'3,3,4')
    end)
    test('剑舞收招后 0.499 秒松开有效，0.5 秒松开失效',function()
        for _,release in ipairs({{.499,'gold'},{.5,'red_pending'}}) do
            local h=setup('red_dance');h:charge();h.state:finishDance(true)
            h.c.now=h.c.now+release[1];h:guard(false)
            eq(h.state.mode,release[2]);eq(h.state.charge,0)
        end
    end)
    test('多人共享同段倍率，重复事件和0.3秒内的新攻击都不重复扣格',function()
        local h=setup('red_dance')
        h:charge();h:guard(false)
        for i=1,3 do
            local hp,shachi=h:hit(h.target(),true)
            eq(hp,30);eq(shachi,15);eq(h.state.energy,300-100*i)
            eq(h:hit(h.target(),true),30)
            eq(h.state.energy,300-100*i)
            h:newLifetime()
            local deadline=h.c.now+.3
            h.c.now=deadline-.001;h.gold:update(h.c)
            eq(h:hit(h.target(),true),30);eq(h.state.energy,300-100*i)
            h:newLifetime()
            h.c.now=deadline;h.gold:update(h.c)
        end
        eq(h:hit(h.target(),true),10);eq(h.state.energy,0)
    end)
    test('零结算不耗格，后续有效纯杀气扣费，持续、反弹和异源走原倍率',function()
        local h=setup('red_dance')
        h:charge();h:guard(false)
        eq(h:hit(h.target(),false),30);eq(h.state.energy,300)
        h.gold:update(h.c);eq(h.state.groupCount,0)
        h.bullet.excluded=true
        eq(h:hit(h.target(),true),10);eq(h.state.energy,300)
        h.bullet.excluded=false
        eq(h:hit(h.target(),true,false,{TagName='Damage.Cause.Reflect'}),10)
        h.bullet.BulletOwnerAvatar={}
        eq(h:hit(h.target(),true),10)
        h.bullet.BulletOwnerAvatar=h.c.pawn
        local hp,shachi=h:hit(h.target(),true,true)
        eq(hp,0);eq(shachi,15);eq(h.state.energy,200)
    end)
    test('原生计算后的结算每段立即扣一格',function()
        local h=setup('red_dance')
        h:charge();h:guard(false)
        local enemy=h.target()
        for i=1,3 do
            local hp,shachi=h:scale(enemy,i==2)
            eq(hp,i==2 and 0 or 30);eq(shachi,15)
            eq(h.state.energy,400-100*i)
            h:settle(enemy,hp,shachi)
            eq(h.state.energy,300-100*i)
            local other=h.target()
            eq(h:scale(other),30)
            h:settle(other,30,15)
            eq(h.state.energy,300-100*i)
            h:newLifetime()
            h.c.now=h.c.now+.3
        end
        eq(h:scale(enemy),10);eq(h.state.energy,0)
    end)
    test('结算沿用原值时不扣费，零伤和反弹仍不扣',function()
        local h=setup('red_dance')
        h:charge();h:guard(false)
        local enemy=h.target()
        eq(h:hit(enemy,false),30)
        h:settle(enemy,10,5,nil,true)
        eq(h.state.energy,300)
        h:settle(enemy,30,15,{TagName='Damage.Cause.Reflect'})
        eq(h.state.energy,300)
        h:settle(enemy,0,0)
        eq(h.state.energy,300);eq(h.state.groupCount,0)
        eq(h:hit(enemy,false),30)
        h:settle(enemy,30,15)
        eq(h.state.energy,200)
    end)
    test('按伤害确认时间计算免扣费窗口，横跨金色到期的攻击不扣费',function()
        local h=setup('red_dance')
        h:charge();h:guard(false)
        local enemy=h.target()
        eq(h:scale(enemy),30)
        h.c.now=h.c.now+.2
        h:settle(enemy,30,15)
        eq(h.state.energy,200)
        local paidAt=h.c.now
        h:newLifetime()
        h.c.now=paidAt+.29
        eq(h:scale(enemy),30);h:settle(enemy,30,15);eq(h.state.energy,200)
        h:newLifetime()
        h.c.now=h.state.goldUntil-.01
        eq(h:scale(enemy),30)
        h.c.now=h.state.goldUntil
        h:settle(enemy,30,15);eq(h.state.energy,200)
        h.gold:update(h.c);eq(h.state.energy,0);eq(h.state.mode,'purple')
    end)
    test('读档清掉旧防御输入，旧键释放不能触发新一轮转金',function()
        local h=setup('red_dance')
        h:charge();eq(h.state.charge,1)
        h.gold:clear()
        h.state:reset('load','next world')
        h.c.scope=h.state.scope
        h.state.now=h.c.now;h.state.mode='red_dance';h.state.energy=300
        h.gold:sync(h.c)
        h:guard(false)
        eq(h.state.charge,0)
        eq(h.state.mode,'red_dance')
        h:charge();h:guard(false)
        eq(h.state.mode,'gold')
    end)
    test('原生 ForEach 的包装键值走完预计算和受击扣费',function()
        local h=setup('red_dance','ForEach')
        h:charge();h:guard(false)
        local hp,shachi=h:hit(h.target(),true)
        eq(hp,30);eq(shachi,15);eq(h.state.energy,200)
    end)
    test('蓝色经共用伤害事件按 1.5 倍结算且不扣金格',function()
        local h=setup('blue_active','ForEach')
        local enemy=h.target()
        local hp,shachi=h:hit(enemy,true)
        eq(hp,15);eq(shachi,7.5);eq(h.state.energy,300)
        eq(h.logs[#h.logs]:find('BLUE damage confirmed',1,true)~=nil,true)
        local count=#h.logs
        h:settle(enemy,hp,shachi);eq(#h.logs,count)
        h.bullet.BulletOwnerAvatar={}
        eq(h:hit(enemy,true),10);eq(#h.logs,count)
        h.bullet.BulletOwnerAvatar=h.c.pawn
        h:scale(enemy);h.blue.binding=nil
        h:settle(enemy,hp,shachi);eq(#h.logs,count)
    end)
    return rows,count
end
