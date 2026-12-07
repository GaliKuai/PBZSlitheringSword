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
                near(effect.DurationMagnitude.ScalableFloatMagnitude.Value,.10)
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
                DurationMagnitude={ScalableFloatMagnitude=setmetatable({Curve={}},{
                    __index=function(_,key)if key=='Value'then return .10000000149011612 end end,
                    __newindex=function(t,key,value)if key~='Value'then rawset(t,key,value)end end})}})end
            return obj('private effect',{Modifiers={mod(2)},GEComponents={},GetOuter=function()return outer end})
        end
        RegisterHook=function(path,pre,post)hooks[path:match(':([^:]+)$')]={pre,post}end
        ExecuteInGameThreadWithDelay=function(_,fn)queue[#queue+1]=fn end
        local presented=0
        local dodge={prepareSidestep=function(_,context,attacker,direction)
            eq(direction=='left'or direction=='right',true);c.previewSide=direction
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

    test('常态零杀气、无架势/防御、其他武器及特殊攻击均触发且不收费',function()
        local s,c,stance,core,attack,flush,tags,module=setup()
        stance.rawGuard=false;stance.stance=nil;c.otherWeapon=true
        c.pawn.AttributeSetBase.Shachi.CurrentValue=0
        tags['CharacterState.Space.Ground']=0
        tags['CharacterState.AbilityState.InSpecialPerform']=1
        tags['CharacterState.Stand.Break']=1
        module.Bullet.excluded='Bullet.Tag.Feature.Deflect.RedEye'
        module.Bullet.BulletSourceAbility=nil
        eq(s:shouldYield(c),true);attack(true)
        eq(c.asc.costCalls,nil);near(c.pawn.AttributeSetBase.Shachi.CurrentValue,0)
        eq(core.energy,200);eq(flush(),1);eq(c.asc.removes,1);eq(s.active,nil)
        eq(tags['CharacterState.Stand.Invulnerable.Dodge'],0)
        local sides={[c.previewSide]=true}
        local random=math.random
        local turn=0;math.random=function()turn=turn+1;return turn%2+1 end
        for i=1,20 do c.now=c.now+.2;attack();sides[c.previewSide]=true end
        math.random=random
        eq(flush(),21);eq(sides.left,true);eq(sides.right,true)
    end)
    test('仍只处理本地玩家同世界敌方攻击并排除防御自身费用',function()
        local s,c,stance,core,attack,flush,tags,module,logs,hooks=setup()
        c.friendly=true;attack();eq(c.asc.applies,nil);c.friendly=false
        local enemy=module.Bullet.BulletOwnerAvatar
        module.Bullet.BulletOwnerAvatar=c.pawn;attack();eq(c.asc.applies,nil)
        module.Bullet.BulletOwnerAvatar=enemy
        hooks.DealDamageToAvatar[1](module,enemy);hooks.DealDamageToAvatar[2](module,enemy);eq(c.asc.applies,nil)
        hooks.DealDamageCustom[1](module,c.pawn,nil,nil,{TagName='Damage.Cause.Deflect.Normal'})
        hooks.DealDamageCustom[2](module,c.pawn);eq(c.asc.applies,nil)
        c.alive=false;attack();eq(flush(),0)
    end)
    test('保护失败或仍掉血也播放预览并报告，不虚构已防伤',function()
        local s,c,stance,core,attack,flush,tags,module,logs=setup()
        c.asc.rejectProtection=true;attack(false,true);eq(flush(),1)
        eq(c.asc.costCalls,nil);near(c.pawn.AttributeSetBase.Shachi.CurrentValue,50)
        eq(#logs>0,true);eq(s.active,nil)
    end)
    test('嵌套重复只播一次，换世界/倒退/死亡清理私有租约',function()
        local s,c,stance,core,attack,flush=setup()
        attack(true);attack();eq(flush(),1)
        c.scope='world2';s:update(c);eq(s.recent,nil)
        c.now=2;attack();eq(flush(),2)
        c.now=.5;s:update(c);eq(s.recent,nil)
        c.alive=false;s:update(c);eq(s.scope,nil);eq(s.effect,nil)
    end)
    test('无动画仍保护且无费用，移除失败保留短租约供更新重试',function()
        local s,c,stance,core,attack,flush,tags=setup()
        c.missingAnimation=true;attack();eq(c.asc.applies,1);eq(flush(),0);eq(c.asc.costCalls,nil)
        c.missingAnimation=false;c.asc.rejectRemove=true;c.now=2;attack()
        eq(s.active~=nil,true);eq(tags['CharacterState.Stand.Invulnerable.Dodge'],1)
        c.asc.rejectRemove=false;s:update(c);eq(s.active,nil);eq(tags['CharacterState.Stand.Invulnerable.Dodge'],0)
    end)
    return rows,count
end
