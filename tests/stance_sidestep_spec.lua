return function(Auto)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function near(a,b)count=count+1;assert(math.abs(a-b)<.00001,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local function setup()
        local hooks,logs,queue,tags={},{},{},{['CharacterState.Space.Ground']=1}
        local function obj(name,t)local o=t or{};o.name=name;return o end
        local function mod(address)
            return {Attribute={AttributeName='Shachi'},ModifierOp=3,
                GetStructAddress=function()return address end,
                ModifierMagnitude={MagnitudeCalculationType=0,ScalableFloatMagnitude={Value=0,Curve={}}}}
        end
        local original=obj('cost template',{Modifiers={mod(1)},GEComponents={}})
        local cls=obj('cost class',{GetCDO=function()return original end})
        local dodgeDefaults=obj('dodge defaults')
        local dodgeEffect=obj('dodge effect',{GetCDO=function()return dodgeDefaults end})
        local pawn=obj('pawn',{AttributeSetBase={Shachi={CurrentValue=50},Shachi_Max={CurrentValue=100},Health={CurrentValue=100}}})
        local c={pawn=pawn,world=obj('world'),asc=obj('asc'),scope='world1',alive=true,now=1}
        local enemy=obj('enemy',{GetWorld=function()return c.world end})
        local stanceClass=obj('/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C')
        local ability=obj('stance',{bIsActive=true,GetClass=function()return stanceClass end,GetAvatarActorFromActorInfo=function()return pawn end})
        local stance={rawGuard=true,guardPressedAt=0,scope=c.scope,dodgeHooksReady=true,stance=ability}
        local source=obj('source',{ActivationCount=1})
        local bullet=obj('bullet',{BulletSourceAbility=source,BulletOwnerAvatar=enemy})
        local module=obj('module',{Bullet=bullet,GetClass=function()return obj('/Script/PBZCombatAsset.PBZ_BulletAttackModule')end})
        function c.asc:GetGameplayTagCount(tag)return tags[tag.TagName]or 0 end
        function c.asc:MakeEffectContext()return{}end
        function c.asc:BP_ApplyGameplayEffectToSelf(effect)
            if effect.DurationPolicy==2 then
                eq(effect.DurationMagnitude.ScalableFloatMagnitude.Value,.10)
                self.applies=(self.applies or 0)+1
                if self.rejectProtection then return {Handle=-1}end
                tags['CharacterState.Stand.Invulnerable.Dodge']=(tags['CharacterState.Stand.Invulnerable.Dodge']or 0)+1
                return{Handle=10}
            end
            self.costCalls=(self.costCalls or 0)+1
            if not self.rejectCost then
                pawn.AttributeSetBase.Shachi.CurrentValue=pawn.AttributeSetBase.Shachi.CurrentValue+effect.Modifiers[1].ModifierMagnitude.ScalableFloatMagnitude.Value
            end
            return{Handle=-1}
        end
        function c.asc:RemoveActiveGameplayEffect()
            if self.rejectRemove then return false end
            tags['CharacterState.Stand.Invulnerable.Dodge']=0;self.removes=(self.removes or 0)+1;return true
        end
        local n={valid=function(o)return type(o)=='table'and o.name~=nil and not o.invalid end,
            context=function()return c end,softSword=function()return not c.otherWeapon end,
            object=function(o)return o end,unwrap=function(o)return o end,text=function(s)return s end,
            ref=function(o)return o end,resolve=function(o)if o and not o.invalid then return o end end,
            sameRef=function(a,b)return a==b end,path=function(o)return o.name end,log=function(s)logs[#logs+1]=s end}
        local native=obj('function',{GetFunctionFlags=function()return 0x400 end})
        n.find=function(path)
            if path:find('GE_DodgeInvulnerable',1,true)then return dodgeEffect end
            if path:find('GE_Cost_Shachi_ToZero',1,true)then return cls end
            if path:find('HasMatchingTag',1,true)then return function(_,tag)return bullet.excluded==tag.TagName end end
            if path:find('FactionUtils',1,true)then return{GetFactionRelation=function()return c.friendly and 0 or 2 end}end
            return native
        end
        FName=function(v)return v end;EObjectFlags={RF_Transient=1}
        StaticConstructObject=function(class,outer)
            if class==dodgeEffect then return obj('private dodge',{GetOuter=function()return outer end,
                DurationMagnitude={ScalableFloatMagnitude={Value=0,Curve={}}}})end
            return obj('private effect',{Modifiers={mod(2)},GEComponents={},GetOuter=function()return outer end})
        end
        RegisterHook=function(path,pre,post)hooks[path:match(':([^:]+)$')]={pre,post}end
        ExecuteInGameThreadWithDelay=function(_,fn)queue[#queue+1]=fn end
        local presented=0
        local dodge={prepareSidestep=function()
            if c.missingAnimation then return end
            return function()presented=presented+1;return true end
        end}
        local core={energy=200}
        local s=Auto.new(n,core,stance,dodge);eq(s:install(),true);s:update(c)
        local function attack(nested,damage)
            hooks.DealDamageToAvatar[1](module,pawn)
            if nested then hooks.DealDamageCustom[1](module,pawn)end
            if damage then pawn.AttributeSetBase.Health.CurrentValue=99 end
            if nested then hooks.DealDamageCustom[2](module,pawn)end
            hooks.DealDamageToAvatar[2](module,pawn)
        end
        local function flush()for _,fn in ipairs(queue)do fn()end;queue={};return presented end
        return s,c,stance,core,attack,flush,tags,module,logs,hooks,original
    end
    test('按住架势保护命中扣杀气上限5%且嵌套原生调用只扣一次',function()
        local s,c,stance,core,attack,flush,tags,_,_,_,original=setup()
        eq(s:shouldYield(c),true)
        attack(true);near(c.pawn.AttributeSetBase.Shachi.CurrentValue,45)
        eq(c.asc.costCalls,1);eq(c.asc.removes,1);eq(s.active,nil)
        eq(tags['CharacterState.Stand.Invulnerable.Dodge'],0);eq(flush(),1);eq(core.energy,200)
        eq(original.Modifiers[1].ModifierOp,3)
        c.now=1.3;c.pawn.AttributeSetBase.Shachi_Max.CurrentValue=200
        attack();near(c.pawn.AttributeSetBase.Shachi.CurrentValue,35);eq(flush(),2)
    end)
    test('不足5%拒绝防护和扣费，恰好费用可以触发到零',function()
        local s,c,stance,core,attack,flush=setup()
        c.pawn.AttributeSetBase.Shachi.CurrentValue=4.99;attack()
        eq(c.asc.applies,nil);near(c.pawn.AttributeSetBase.Shachi.CurrentValue,4.99);eq(flush(),0)
        c.pawn.AttributeSetBase.Shachi.CurrentValue=5;attack()
        near(c.pawn.AttributeSetBase.Shachi.CurrentValue,0);eq(flush(),1)
    end)
    test('点按、松开、其他武器、空中、演出、破防和敌我身份边界隔离',function()
        local s,c,stance,core,attack,flush,tags,module=setup()
        stance.guardPressedAt=.9;eq(s:shouldYield(c),false);attack();eq(c.asc.applies,nil)
        stance.guardPressedAt=0;stance.rawGuard=false;attack();eq(c.asc.applies,nil)
        stance.rawGuard=true;c.otherWeapon=true;attack();eq(c.asc.applies,nil);c.otherWeapon=false
        for _,tag in ipairs({'CharacterState.Stand.Break','CharacterState.AbilityState.InSpecialPerform'})do
            tags[tag]=1;attack();eq(c.asc.applies,nil);tags[tag]=0
        end
        tags['CharacterState.Space.Ground']=0;attack();eq(c.asc.applies,nil);tags['CharacterState.Space.Ground']=1
        c.friendly=true;attack();eq(c.asc.applies,nil);c.friendly=false
        module.Bullet.excluded='Bullet.Tag.Feature.Deflect.RedEye';attack();eq(c.asc.applies,nil)
        module.Bullet.excluded=nil
        module.Bullet.GetSourceAction=function()return{name='source action',DeflectBulletType=3}end
        attack();eq(c.asc.applies,nil)
        eq(flush(),0);eq(core.energy,200)
    end)
    test('防护失败不扣费，费用被拒绝撤销防护，实际受伤则退还观察到的扣量',function()
        local s,c,stance,core,attack,flush,tags=setup()
        c.asc.rejectProtection=true;attack();eq(c.asc.costCalls,nil);eq(flush(),0)
        c.asc.rejectProtection=false;c.asc.rejectCost=true;attack()
        near(c.pawn.AttributeSetBase.Shachi.CurrentValue,50);eq(tags['CharacterState.Stand.Invulnerable.Dodge'],0)
        c.asc.rejectCost=false;attack(false,true)
        near(c.pawn.AttributeSetBase.Shachi.CurrentValue,50);eq(flush(),0);eq(s.active,nil)
    end)
    test('同一次攻击重复通知不重复扣费，换作用域及时间回退清理',function()
        local s,c,stance,core,attack,flush=setup()
        attack();attack(true);near(c.pawn.AttributeSetBase.Shachi.CurrentValue,45);eq(flush(),1)
        c.scope='world2';stance.scope=c.scope;s:update(c)
        eq(s.recent,nil);eq(s:shouldYield(c),true)
        attack();near(c.pawn.AttributeSetBase.Shachi.CurrentValue,40)
        c.now=.5;s:update(c);eq(s.recent,nil)
        c.alive=false;s:update(c);eq(s.scope,nil);eq(s.costEffect,nil)
    end)
    test('无动画不扣费，移除防护失败保留句柄并在更新中有限重试',function()
        local s,c,stance,core,attack,flush,tags=setup()
        c.missingAnimation=true;attack();eq(c.asc.applies,nil)
        c.missingAnimation=false;c.asc.rejectRemove=true;attack()
        eq(s.active~=nil,true);eq(tags['CharacterState.Stand.Invulnerable.Dodge'],1)
        c.asc.rejectRemove=false;s:update(c);eq(s.active,nil);eq(tags['CharacterState.Stand.Invulnerable.Dodge'],0)
    end)
    test('已经承诺的格挡不抢占，其原生费用结算不被识别为来袭攻击',function()
        local s,c,stance,core,attack,flush,tags,module,logs,hooks=setup()
        stance.stance['In Deflect']=true;eq(s:shouldYield(c),false);attack();eq(c.asc.applies,nil)
        stance.stance['In Deflect']=false
        hooks.DealDamageCustom[1](module,c.pawn,nil,nil,{TagName='Damage.Cause.Deflect.Normal'})
        hooks.DealDamageCustom[2](module,c.pawn)
        eq(c.asc.applies,nil);eq(c.asc.costCalls,nil)
        eq(s:shouldYield(c),true)
    end)
    return rows,count
end
