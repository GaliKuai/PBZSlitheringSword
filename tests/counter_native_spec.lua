return function(CN)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/GA_Hun_SlitheringSword_DB4.GA_Hun_SlitheringSword_DB4_C'
    local TIMELINE='/Script/LegoAbility.LegoAbility:PlayTimeline'
    local IMPACT='/PBZDeflectSystem/BPL_DeflectUtils.BPL_DeflectUtils_C:Play Impact'
    local END='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Base/BP_Hun_SlitheringSword_DeflectHeavyBase.BP_Hun_SlitheringSword_DeflectHeavyBase_C:K2_OnEndAbility'
    local function setup()
        local id=0
        local function obj(path,fields)
            id=id+1;local address=id;local o=fields or{}
            o.path=path;o.GetAddress=function()return address end;o.IsValid=function()return true end
            return o
        end
        local world=obj('World');local player=obj('Player');local target=obj('ActualAttacker',{GetWorld=function()return world end})
        local bullet=obj('IncomingBullet');local klass=obj(CLASS)
        local ability=obj('Counter',{GetClass=function()return klass end,GetAvatarActorFromActorInfo=function()return player end,ActivationCount=7})
        local c={pawn=player,world=world,scope='scope',now=1,alive=true}
        local w={armed=true,scope=c.scope,begin=function(self,...)self.began={...}end,perfect=function(self,...)self.perfected={...}end,
            ended=function(self,...)self.finished={...}end,clear=function(self,why)self.failure=why end}
        local function param(o)return {kind='param',get=function()return o end}end
        local function weak(o)return {kind='weak',Get=function()return o end}end
        local n={valid=function(o)return type(o)=='table'and type(o.IsValid)=='function'and o:IsValid()end,
            path=function(o)return o and o.path end,context=function()return c end,text=function(x)return x end,log=function()end,
            unwrap=function(x)return type(x)=='table'and x.kind=='param'and x:get()or x end}
        n.object=function(x)x=n.unwrap(x);if type(x)=='table'and x.kind=='weak'then return x:Get()end;return x end
        n.ref=function(o)return o end;n.sameRef=function(a,b)return a==b end
        n.resolve=function(o)return o end
        local functions={};local hasTag=setmetatable(obj('HasTag'),{__call=function(_,pawn,tag)eq(pawn,player);eq(tag.TagName,'Weapon.Type.SlitheringSword');return true end})
        n.find=function(path)
            if path:find(':HasMatchingGameplayTag',1,true)then return hasTag end
            functions[path]=functions[path]or obj(path,{GetFunctionFlags=function()
                return (path==TIMELINE or path:find('/Script/SGameCombatSystem.Bullet',1,true)) and 0x400 or 0
            end})
            return functions[path]
        end
        FName=function(x)return x end
        local hooks={};local installed=0
        RegisterHook=function(path,pre,post)
            eq(type(pre),'function');if path==TIMELINE then eq(type(post),'function')end
            hooks[path]=(path==TIMELINE or path:find('BulletAttackModule:',1,true)) and pre or post or pre
            installed=installed+1;return installed,installed
        end
        local native=CN.new(n,w);native:install()
        return native,n,w,hooks,c,ability,target,bullet,param,weak,klass,functions,obj
    end
    test('精确借力打力开始与结束参数，注册幂等',function()
        local s,n,w,h,c,a,t,b,p=setup();eq(s:install(),true);eq(n.softSword(c),true)
        for name in pairs(h)do eq(name:find('EventReceived_',1,true)==nil,true)end
        h[TIMELINE](p(a));eq(w.began[2],a);eq(w.began[3],7)
        h[END](p(a),p(false));eq(w.finished[4],false);eq(w.failure,nil)
    end)
    test('只升级本地有势能的反击帧，并在帧结束后回收',function()
        local s,n,w,h,c,a,t,b,p,weak,klass,functions,obj=setup()
        local begin='/PBZDeflectSystem/Actions/GAA_DeflectFrame.GAA_DeflectFrame_C:Received_ActionBegin'
        local finish='/PBZDeflectSystem/Actions/GAA_DeflectFrame.GAA_DeflectFrame_C:Received_ActionEnd'
        local timeline=obj('Timeline',{GetOuter=function()return a end})
        local action=obj('Frame',{GetAbility=function()return a end,GetOuter=function()return timeline end,
            ['Prepare Event']={TagName='GameplayEvent.Ability.Action.SlitheringSword.DeflectAttack.Prepare'},
            ['Melee Result']={TagName='Deflect.Result.Perfect'},
            ['Projectile Result']={TagName='Deflect.Result.Perfect'}})
        w.cast={id='cast',count=7,ref=a};w.core={counter={tier=0}}
        h[begin](p(action));eq(action['Melee Result'].TagName,'Deflect.Result.Perfect')
        w.core.counter.tier=1
        local foreign=obj('ForeignOuter',{GetOuter=function()return t end})
        action.GetOuter=function()return foreign end
        h[begin](p(action));eq(action['Melee Result'].TagName,'Deflect.Result.Perfect')
        action.GetOuter=function()return timeline end
        h[begin](p(action));eq(action['Melee Result'].TagName,'Deflect.Result.PerfectCounter')
        eq(action['Projectile Result'].TagName,'Deflect.Result.Perfect')
        n.restoreCounterFrame('old');eq(action['Melee Result'].TagName,'Deflect.Result.PerfectCounter')
        h[finish](p(action));eq(action['Melee Result'].TagName,'Deflect.Result.Perfect')
        h[begin](p(action));n.restoreCounterFrame('cast')
        eq(action['Melee Result'].TagName,'Deflect.Result.Perfect')
    end)
    test('补偿倍率只应用到本次反击的原生判定且不重复叠加',function()
        local s,n,w,h,c,a,t,b,p,weak,klass,functions,obj=setup()
        w.cast={count=7,ref=a,damageMultiplier=2};b.BulletSourceAbility=a;b.BulletOwnerAvatar=c.pawn
        local module=obj('AttackModule',{Bullet=b,GetClass=function()return obj('/Script/PBZCombatAsset.PBZ_BulletAttackModule')end,
            BulletData=obj('/PBZCombatAsset/ActorData/Players/Hun/BulletData/SlitheringSword/Attack/B_Hun_SlitheringSword_DB4_01.B_Hun_SlitheringSword_DB4_01')})
        local values={}
        function module:AddModifier(tag,kind,multiplier)eq(kind,1);eq(multiplier,2);values[#values+1]=tag.TagName end
        local init=h['/Script/SGameCombatSystem.BulletModuleBase:OnBulletInitialized']
        local damage=h['/Script/SGameCombatSystem.BulletAttackModule:DealDamageToAvatar']
        b.BulletOwnerAvatar=t;damage(p(module));eq(#values,0)
        b.BulletOwnerAvatar=c.pawn;a.ActivationCount=8;damage(p(module));eq(#values,0)
        a.ActivationCount=7;init(p(module));damage(p(module));eq(#values,2)
        eq(values[1],'Damage.Attack.Target.PhysicalDamage');eq(values[2],'Damage.Attack.Target.ElementDamage')
        init(p(module));damage(p(module));eq(#values,4)
    end)
    test('完美结果绑定原生攻击者，弱引用解析，不使用当前锁定目标',function()
        local s,n,w,h,c,a,t,b,p,weak=setup()
        h[IMPACT](p({}),p(a),p(3),p({DeflectResult={TagName='Deflect.Result.Perfect'},DefenderAvatar=weak(c.pawn),SourceAvatar=weak(t),SourceBullet=weak(b)}))
        eq(w.perfected[4],t);eq(w.perfected[5],b);eq(w.perfected[3],7);eq(w.failure,nil)
    end)
    test('普通格挡、其他软剑技能、外来玩家和失效目标均不认作借力打力成功',function()
        local s,n,w,h,c,a,t,b,p,weak,klass=setup()
        local f={DeflectResult={TagName='Deflect.Result.Normal'},DefenderAvatar=c.pawn,SourceAvatar=t,SourceBullet=b}
        h[IMPACT](p({}),p(a),p(3),p(f));eq(w.perfected,nil)
        f.DeflectResult.TagName='Deflect.Result.Perfect';klass.path=CLASS..'_DB1';h[IMPACT](p({}),p(a),p(3),p(f));eq(w.perfected,nil)
        klass.path=CLASS;f.DefenderAvatar=t;h[IMPACT](p({}),p(a),p(3),p(f));eq(w.perfected,nil)
        f.DefenderAvatar=c.pawn;f.SourceAvatar=weak(nil);h[IMPACT](p({}),p(a),p(3),p(f));eq(w.perfected,nil)
        w.armed=false;h[TIMELINE](p(a));eq(w.began,nil)
    end)
    test('五个DB变体匹配精确类，C绝学不能冒充LB加Y借力打力',function()
        local s,n,w,h,c,a,t,b,p,weak,klass=setup()
        local root='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/'
        for i=1,5 do
            local name='GA_Hun_SlitheringSword_DB'..i;klass.path=root..name..'.'..name..'_C'
            w.began=nil;h[klass.path..':K2_ActivateAbility'](p(a));eq(w.began[2],a)
            w.finished=nil;h[END](p(a),p(false));eq(w.finished[4],false)
        end
        klass.path=root..'GA_Hun_SlitheringSword_C.GA_Hun_SlitheringSword_C_C'
        w.began=nil;h[TIMELINE](p(a));eq(w.began,nil)
        h[IMPACT](p({}),p(a),p(3),p({DeflectResult={TagName='Deflect.Result.Perfect'}}));eq(w.perfected,nil)
    end)
    test('非灵蛇只注册共享防御事件，持剑后补齐全部防反变体且不重复',function()
        local _,n,w,_,c=setup()
        local find=n.find;local privateReads,registered,retained=0,{},0
        n.find=function(path)
            if path:find('/Abilities/SlitheringSword/',1,true)then privateReads=privateReads+1 end
            return find(path)
        end
        RegisterHook=function(path)eq(registered[path],nil);registered[path]=true;retained=retained+1 end
        local counter=CN.new(n,w)
        eq(counter:install(false),false);eq(counter.sharedReady,true);eq(privateReads,0)
        eq(registered[TIMELINE],true);eq(registered[IMPACT],true);eq(registered[END],nil)
        eq(counter:install(true),true);eq(registered[END],true)
        for i=1,5 do
            local name='GA_Hun_SlitheringSword_DB'..i
            eq(registered['/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/'..name..'.'..name..'_C:K2_ActivateAbility'],true)
        end
        local saved=retained;eq(counter:install(false),true);eq(retained,saved)
    end)
    return rows,count
end
