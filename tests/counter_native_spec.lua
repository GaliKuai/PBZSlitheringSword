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
        local w={armed=true,begin=function(self,...)self.began={...}end,perfect=function(self,...)self.perfected={...}end,
            ended=function(self,...)self.finished={...}end,clear=function(self,why)self.failure=why end}
        local function param(o)return {kind='param',get=function()return o end}end
        local function weak(o)return {kind='weak',Get=function()return o end}end
        local n={valid=function(o)return type(o)=='table'and type(o.IsValid)=='function'and o:IsValid()end,
            path=function(o)return o and o.path end,context=function()return c end,text=function(x)return x end,log=function()end,
            unwrap=function(x)return type(x)=='table'and x.kind=='param'and x:get()or x end}
        n.object=function(x)x=n.unwrap(x);if type(x)=='table'and x.kind=='weak'then return x:Get()end;return x end
        local functions={};local hasTag=setmetatable(obj('HasTag'),{__call=function(_,pawn,tag)eq(pawn,player);eq(tag.TagName,'Weapon.Type.SlitheringSword');return true end})
        n.find=function(path)
            if path:find(':HasMatchingGameplayTag',1,true)then return hasTag end
            functions[path]=functions[path]or obj(path,{GetFunctionFlags=function()return path==TIMELINE and 0x400 or 0 end})
            return functions[path]
        end
        FName=function(x)return x end
        local hooks={};local installed=0
        RegisterHook=function(path,pre,post)
            eq(type(pre),'function');if path==TIMELINE then eq(type(post),'function')end
            hooks[path]=path==TIMELINE and pre or post or pre;installed=installed+1;return installed,installed
        end
        local native=CN.new(n,w);native:install()
        return native,n,w,hooks,c,ability,target,bullet,param,weak,klass,functions
    end
    test('精确借力打力开始与结束参数，注册幂等',function()
        local s,n,w,h,c,a,t,b,p=setup();eq(s:install(),true);eq(n.softSword(c),true)
        h[TIMELINE](p(a));eq(w.began[2],a);eq(w.began[3],7)
        h[END](p(a),p(false));eq(w.finished[4],false);eq(w.failure,nil)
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
    return rows,count
end
