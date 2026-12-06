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
    local function setup(mode)
        local hooks={}
        local attack='/Script/SGameCombatSystem.BulletAttackModule:'
        local modulePath='/Script/SGameCombatSystem.BulletModuleBase:'
        local taken='/PBZCombatAsset/Prototypes/Abilities/GA_CommonUtilitiesPassive.GA_CommonUtilitiesPassive_C:OnTaken'
        local c={alive=true,scope='world',now=1,pawn={},world={},asc={}}
        local input={down=false,paused=false}
        local dodgeAction={}
        local inputComponent={AbilitySystem=c.asc,IsHolding=function(_,action)
            assert(action==dodgeAction,'gold must listen to the native dodge action')
            return input.down
        end}
        local source={ActivationCount=2,GetAvatarActorFromActorInfo=function()return c.pawn end}
        local data={}
        local bullet={BulletOwnerAvatar=c.pawn,BulletSourceAbility=source,GetAddress=function(self)return self end}
        local module={Bullet=bullet,BulletData=data,GetClass=function()
            return {path='/Script/PBZCombatAsset.PBZ_BulletAttackModule'}
        end,GetAddress=function(self)return self end,IsA=function()return true end}
        local function target()
            return {GetWorld=function()return c.world end,AttributeSetBase={
                Health={CurrentValue=100},Shachi={CurrentValue=80},
            }}
        end
        local n={
            context=function()return c end,valid=function(o)return type(o)=='table' end,
            unwrap=function(o)return o end,object=function(o)return o end,ref=function(o)return o end,
            sameRef=function(a,b)return a~=nil and a==b end,resolve=function(o)return o end,
            path=function(o)return o.path end,text=function(t)return t end,
            log=function(message)
                assert(not message:find('hook failed',1,true),message)
            end,
            find=function(path)
                if path=='/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge' then return dodgeAction end
                if path=='/Script/SGameInputSystem.Default__SGameInputUtils' then
                    return {GetSGameInputComponent=function(_,pawn)
                        assert(pawn==c.pawn)
                        return inputComponent
                    end}
                end
                if path=='/Script/Engine.Default__GameplayStatics' then
                    return {IsGamePaused=function()return input.paused end}
                end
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
        local blue={activeState=function()if not mode and state.mode=='blue_pending' then return state end end}
        local gold=Gold.new(n,live,window,blue)
        gold:install()
        gold:update(c)
        eq(gold.ready,true)
        local h={gold=gold,c=c,state=state,window=window,target=target,bullet=bullet,data=data,input=input}
        function h:dodge(held)
            input.down=held
            gold:update(c)
        end
        function h:charge()
            self:dodge(true)
            c.now=c.now+cfg.goldChargeSeconds+.001
            gold:update(c)
        end
        function h:scale(shachiOnly)
            local values={PhysicalDamage=shachiOnly and 0 or 10,ElementDamage=0,AngerDamage=5}
            local function key(tag)return tag.TagName:match('([^.]+)$')end
            local map={Contains=function(_,tag)return values[key(tag)]~=nil end,Find=function(_,tag)
                return {get=function()return values[key(tag)] end,set=function(_,v)values[key(tag)]=v end}
            end}
            hooks[attack..'GetModifiedAttackData'].post(module,map)
            return values.PhysicalDamage,values.AngerDamage
        end
        function h:settle(enemy,hp,shachi,cause)
            local function entry(value) return {get=function()return value end} end
            local payload={
                DamageSource=module,TargetActor=enemy,DamageCause=cause,
                GetClass=function()return {path='/Script/SGameAttributes.DamageTakenPayload'} end,
                GetDamageSourceOwner=function()return bullet.BulletOwnerAvatar end,
                GetDamageData=function()
                    return {
                        [entry({TagName='Damage.Damage.Target.GeneralDamage.Physical'})]=entry(hp),
                        [entry({TagName='Damage.Damage.Target.AngerDamage'})]=entry(shachi),
                    }
                end,
            }
            hooks[taken].pre({GetAvatarActorFromActorInfo=function()return enemy end},{OptionalObject=payload})
        end
        function h:hit(enemy,apply,shachiOnly,nested,customCause)
            local method=hooks[attack..(customCause and 'DealDamageCustom' or 'DealDamageToAvatar')]
            method.pre(module,enemy,nil,nil,customCause)
            if nested then
                local components={GetOwner=function()return enemy end}
                hooks[attack..'TryAttack'].pre(module,components)
            end
            local hp,shachi=self:scale(shachiOnly)
            if apply then
                local a=enemy.AttributeSetBase
                a.Health.CurrentValue=a.Health.CurrentValue-hp
                a.Shachi.CurrentValue=a.Shachi.CurrentValue-shachi
            end
            if nested then hooks[attack..'TryAttack'].post(module,true) end
            method.post(module)
            return hp,shachi
        end
        function h:newLifetime()
            hooks[modulePath..'OnBulletReactivated'].post(module)
        end
        return h
    end
    test('跨武器按住原生闪避充满后松开才转金，防御键和架势标记不充金',function()
        local h=setup()
        h.state:setLB(true)
        h.state.locked=true
        h.c.now=h.c.now+cfg.goldChargeSeconds+.001;h.gold:update(h.c)
        eq(h.state.charge,0)
        h:charge()
        eq(h.state.mode,'blue_pending');eq(h.state.charge,1)
        h.state:setLB(false)
        eq(h.state.mode,'blue_pending')
        h:dodge(false)
        eq(h.gold:activeState(),h.state);eq(h.state.mode,'gold')
        h.state:switchWeapon('Other')
        eq(h.state.mode,'gold')
        h.c.now=h.c.now+cfg.goldActiveSeconds+.01;h.gold:update(h.c)
        eq(h.state.mode,'purple');eq(h.state.energy,0)
    end)
    test('五连起手立即可充金，原生收招不覆盖已转金',function()
        local h=setup('red_dance')
        h:charge();eq(h.state.charge,1);eq(h.state.mode,'red_dance')
        h:dodge(false)
        eq(h.state.mode,'gold');eq(h.state:finishDance(true),false);eq(h.state.mode,'gold')
    end)
    test('五连期间的充金进度接到收招后的完整两秒窗口',function()
        local h=setup('red_dance')
        h.c.now=h.c.now+3;h.gold:update(h.c)
        h:dodge(true)
        h.c.now=h.c.now+cfg.goldChargeSeconds*.5;h.gold:update(h.c)
        local progress=h.state.charge
        eq(progress>0 and progress<1,true)
        eq(h.state:finishDance(true),true)
        eq(h.state.mode,'red_pending');eq(h.state.pending,2);eq(h.state.charge,progress)
        h.c.now=h.c.now+cfg.goldChargeSeconds*.5+.001;h.gold:update(h.c)
        eq(h.state.pending,2);eq(h.state.charge,1)
        h:dodge(false);eq(h.state.mode,'gold')
    end)
    test('多人共享同段倍率，嵌套调用和0.3秒内的新攻击都不重复扣格',function()
        local h=setup('red_pending')
        h:charge();h:dodge(false)
        for i=1,3 do
            local hp,shachi=h:hit(h.target(),true,false,true)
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
        local h=setup('red_pending')
        h:charge();h:dodge(false)
        eq(h:hit(h.target(),false),30);eq(h.state.energy,300)
        h.gold:update(h.c);eq(h.state.groupCount,0)
        h.bullet.excluded=true
        eq(h:hit(h.target(),true),10);eq(h.state.energy,300)
        h.bullet.excluded=false
        eq(h:hit(h.target(),true,false,false,{TagName='Damage.Cause.Reflect'}),10)
        h.bullet.BulletOwnerAvatar={}
        eq(h:hit(h.target(),true),10)
        h.bullet.BulletOwnerAvatar=h.c.pawn
        local hp,shachi=h:hit(h.target(),true,true)
        eq(hp,0);eq(shachi,15);eq(h.state.energy,200)
    end)
    test('普通反射外层缺席时，敌方结算每段立即扣一格',function()
        local h=setup('red_pending')
        h:charge();h:dodge(false)
        local enemy=h.target()
        for i=1,3 do
            local hp,shachi=h:scale(i==2)
            eq(hp,i==2 and 0 or 30);eq(shachi,15)
            eq(h.state.energy,400-100*i)
            h:settle(enemy,hp,shachi)
            eq(h.state.energy,300-100*i)
            local other=h.target()
            eq(h:scale(),30)
            h:settle(other,30,15)
            eq(h.state.energy,300-100*i)
            h:newLifetime()
            h.c.now=h.c.now+.3
        end
        eq(h:scale(),10);eq(h.state.energy,0)
    end)
    test('晚于原生外层返回的结算仍扣一格，零伤和反弹不扣',function()
        local h=setup('red_pending')
        h:charge();h:dodge(false)
        local enemy=h.target()
        eq(h:hit(enemy,false),30)
        h:settle(enemy,30,15,{TagName='Damage.Cause.Reflect'})
        eq(h.state.energy,300)
        h:settle(enemy,0,0)
        eq(h.state.energy,300);eq(h.state.groupCount,0)
        eq(h:hit(enemy,false),30)
        h:settle(enemy,30,15)
        eq(h.state.energy,200)
    end)
    test('按伤害确认时间计算免扣费窗口，横跨金色到期的攻击不扣费',function()
        local h=setup('red_pending')
        h:charge();h:dodge(false)
        local enemy=h.target()
        eq(h:scale(),30)
        h.c.now=h.c.now+.2
        h:settle(enemy,30,15)
        eq(h.state.energy,200)
        local paidAt=h.c.now
        h:newLifetime()
        h.c.now=paidAt+.29
        eq(h:scale(),30);h:settle(enemy,30,15);eq(h.state.energy,200)
        h:newLifetime()
        h.c.now=h.state.goldUntil-.01
        eq(h:scale(),30)
        h.c.now=h.state.goldUntil
        h:settle(enemy,30,15);eq(h.state.energy,200)
        h.gold:update(h.c);eq(h.state.energy,0);eq(h.state.mode,'purple')
    end)
    test('暂停时清除闪避输入，未观察到的松开不触发转金',function()
        local h=setup('red_pending')
        h:charge();eq(h.state.charge,1)
        h.input.paused=true
        h:dodge(false)
        eq(h.state.charge,0)
        h.input.paused=false
        h:dodge(false)
        eq(h.state.mode,'red_pending')
        h:charge();h:dodge(false)
        eq(h.state.mode,'gold')
    end)
    return rows,count
end
