return function(Auto)
    local rows,checks={},0
    local function eq(a,b)checks=checks+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)
        local ok,why=pcall(fn)
        rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)}
    end
    local function setup()
        local world,enemy={},{}
        local pawn={AttributeSetBase={Health={CurrentValue=100}}}
        local ability={ActivationCount=1}
        function ability:GetAddress()return 3 end
        function ability:GetAvatarActorFromActorInfo()return pawn end
        function enemy:GetWorld()return world end
        local bullet={BulletSourceAbility=ability,BulletOwnerAvatar=enemy,GetAddress=function()return 5 end}
        local module={Bullet=bullet,GetClass=function()return '/Script/PBZCombatAsset.PBZ_BulletAttackModule' end}
        local c={world=world,pawn=pawn,now=1,alive=true,scope='player',asc={}}
        local core={energy=100,scope=c.scope,generation=1}
        local hooks,view={},{}
        local tags=0
        function c.asc:GetGameplayTagCount(t)
            return t.TagName:find('Invulnerable',1,true) and tags or 0
        end
        function c.asc:MakeEffectContext()return {} end
        function c.asc:BP_ApplyGameplayEffectToSelf()tags=1;return {Handle=7} end
        function c.asc:RemoveActiveGameplayEffect(h)eq(h.Handle,7);tags=0;return true end
        local n={
            context=function()return c end,valid=function(o)return o~=nil end,softSword=function()return true end,
            ref=function(o)return o end,resolve=function(o)return o end,object=function(o)return o end,
            path=function(o)return o end,text=function(o)return o end,unwrap=function(o)return o end,
            sameRef=function(a,b)return a~=nil and a==b end,log=function()end,
            find=function(path)
                if path:find('FactionUtils',1,true) then return {GetFactionRelation=function()return 2 end} end
                return {GetFunctionFlags=function()return path:find('Play Impact',1,true) and 0 or 0x400 end}
            end,
        }
        FName=function(t)return t end
        RegisterHook=function(path,pre,post)hooks[path:match('([^:]+)$')]={pre=pre,post=post}end
        ExecuteInGameThreadWithDelay=function(_,fn)view[#view+1]=fn end
        local adapter=Auto.new(n,core,{prepareSidestep=function(_,ctx,source)
            eq(ctx,c);eq(source,enemy);return function()end
        end})
        adapter:install()
        eq(adapter.ready,true)
        return core,c,hooks,module,view,ability,bullet
    end
    test('一次漏防只扣一次势能并立即回收原生无敌，余额不足扣完',function()
        local core,c,h,m,view=setup()
        local hit=h.DealDamageToAvatar
        core.energy=75
        hit.pre(m,c.pawn);hit.pre(m,c.pawn)
        eq(c.asc:GetGameplayTagCount({TagName='Invulnerable'}),1)
        hit.post(m,c.pawn);eq(core.energy,75)
        hit.post(m,c.pawn);eq(core.energy,25);eq(#view,1)
        eq(c.asc:GetGameplayTagCount({TagName='Invulnerable'}),0)
        h.DealDamageCustom.pre(m,c.pawn);h.DealDamageCustom.post(m,c.pawn)
        eq(core.energy,25);eq(#view,1)
        c.now=1.2
        hit.pre(m,c.pawn);hit.post(m,c.pawn)
        eq(core.energy,0);eq(#view,2)
    end)
    test('格挡成功、其他受击者或原生免疫失效时不扣势能',function()
        local core,c,h,m,view,ability,bullet=setup()
        h['Play Impact'].pre(nil,ability,nil,{DefenderAvatar=c.pawn,SourceBullet=bullet,DeflectResult={TagName='Deflect.Result.Normal'}})
        local hit=h.DealDamageToAvatar
        hit.pre(m,c.pawn);hit.post(m,c.pawn);eq(core.energy,100)
        c.now=1.5
        hit.pre(m,{});hit.post(m,{});eq(core.energy,100)
        hit.pre(m,c.pawn);c.pawn.AttributeSetBase.Health.CurrentValue=80
        hit.post(m,c.pawn)
        eq(core.energy,100);eq(#view,0)
        eq(c.asc:GetGameplayTagCount({TagName='Invulnerable'}),0)
    end)
    return rows,checks
end
