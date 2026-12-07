-- Held-guard stance reaction. Protection is leased only around a native hit;
-- cost uses a private Instant GE, never a Lua-built GameplayAttribute or energy.
local M={}
local ATTACK='/Script/SGameCombatSystem.BulletAttackModule:'
local EFFECT='/PBZCombatAsset/Prototypes/GameplayEffects/GE_DodgeInvulnerable.GE_DodgeInvulnerable_C'
local COST='/PBZCombatAsset/Prototypes/Abilities/Base/GE/GE_Cost_Shachi_ToZero.GE_Cost_Shachi_ToZero_C'
local SWORD='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
local INVULNERABLE='CharacterState.Stand.Invulnerable'
local DODGE_TAG=INVULNERABLE..'.Dodge'
local EXCLUDED={'RedEye','BlueEye','PowerAttack','CanDodgeAfterDeflect','ImmediateDodgeAfterDeflect','HoldDeflect'}
function M.new(N,core,stance,dodge)
    local s={hooks={},serial=0}
    local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
    local function has(c,name)return c.asc:GetGameplayTagCount({TagName=FName(name)})>0 end
    local function asset(path)
        local o=N.find(path)
        if not o and type(LoadAsset)=='function'then o=LoadAsset(path)end
        return N.valid(o)and o or nil
    end
    local function shachi(c)return c.pawn.AttributeSetBase.Shachi.CurrentValue end
    local function reactions(c)
        return c.asc:GetGameplayTagCount({TagName=FName('CharacterState.Hitreact.Phase.Act')})
            +c.asc:GetGameplayTagCount({TagName=FName('CharacterState.Hitreact.Phase.Combo')})
            +c.asc:GetGameplayTagCount({TagName=FName('CharacterState.Stand.Break')})
    end
    local function report(why)
        if s.lastError~=tostring(why)then s.lastError=tostring(why);N.log('AUTO SIDESTEP failed: '..s.lastError)end
    end
    local function activeStance(c)
        local a=N.resolve(stance.stance)
        if not a or not a.bIsActive or not N.valid(a:GetClass())or N.path(a:GetClass())~=SWORD
            or not N.sameRef(N.ref(c.pawn),a:GetAvatarActorFromActorInfo())then return end
        return a
    end
    function s:shouldYield(c)
        local ability=activeStance(c)
        if not ability or ability['In Deflect']==true or ability['In Impact']==true then return false end
        return self.ready and self.scope==c.scope and N.resolve(self.costEffect)and N.resolve(self.effect)
            and stance.dodgeHooksReady and stance.rawGuard and c.alive and c.scope==stance.scope
            and stance.guardPressedAt and c.now-stance.guardPressedAt>=.18
            and N.softSword(c)and has(c,'CharacterState.Space.Ground')
            and not has(c,'CharacterState.Stand.Break')and not has(c,'CharacterState.AbilityState.InSpecialPerform')
    end
    function s:guardYielded(c)
        if self.gateScope~=c.scope then
            self.gateScope=c.scope;N.log('AUTO SIDESTEP original guard gates yielded')
        end
    end
    local function change(c,amount)
        local effect=assert(N.resolve(s.costEffect),'private cost effect unavailable')
        local mod=N.unwrap(effect.Modifiers[1])
        mod.ModifierMagnitude.ScalableFloatMagnitude.Value=amount
        assert(mod.ModifierMagnitude.ScalableFloatMagnitude.Value==amount,'cost magnitude write rejected')
        local before=shachi(c)
        c.asc:BP_ApplyGameplayEffectToSelf(effect,1,c.asc:MakeEffectContext())
        local after=shachi(c)
        assert(finite(after)and math.abs((after-before)-amount)<.002,'Shachi delta differs from requested cost')
        return after
    end
    local function release(lease)
        if not lease.handle then return true end
        local asc=N.resolve(lease.asc)
        if asc then
            local removed=asc:RemoveActiveGameplayEffect(lease.handle,-1)
            assert(removed or asc:GetGameplayTagCount({TagName=FName(DODGE_TAG)})<=lease.dodgeBefore,
                'dodge invulnerability removal rejected')
        end
        lease.handle=nil;return true
    end
    function s:update(c)
        if self.active then
            local ok,why=pcall(release,self.active)
            if not ok then report(why);return end
            self.active=nil
        end
        if not c or not c.alive then self.scope=nil;self.costEffect=nil;self.effect=nil;self.recent=nil;return end
        if self.scope~=c.scope or self.lastTime and c.now<self.lastTime then
            self.scope=c.scope;self.costEffect=nil;self.effect=nil;self.recent=nil;self.prepareFailed=nil;self.gateScope=nil
        end
        self.lastTime=c.now
        if not N.resolve(self.costEffect)then self.costEffect=nil end
        if not N.resolve(self.effect)then self.effect=nil end
        if not self.ready or self.costEffect and self.effect or self.prepareFailed then return end
        local ok,why=pcall(function()
            local cls=assert(asset(COST),'cost template class unavailable')
            local original=cls:GetCDO()
            assert(N.valid(original)and #original.Modifiers==1 and #original.GEComponents==0,
                'cost template layout differs')
            local source=N.unwrap(original.Modifiers[1])
            assert(N.text(source.Attribute.AttributeName)=='Shachi','cost template is not ordinary Shachi')
            local effect=StaticConstructObject(cls,c.asc,FName('None'),EObjectFlags.RF_Transient,0,false,false,original)
            assert(N.valid(effect)and not N.sameRef(N.ref(original),effect)
                and N.sameRef(N.ref(c.asc),effect:GetOuter()),'cost effect copy ownership mismatch')
            local mod=N.unwrap(effect.Modifiers[1])
            assert(mod:GetStructAddress()~=source:GetStructAddress(),'cost effect shares modifier storage')
            effect.DurationPolicy=0
            mod.ModifierOp=0;mod.ModifierMagnitude.MagnitudeCalculationType=0
            local value=mod.ModifierMagnitude.ScalableFloatMagnitude
            value.Value=0;value.Curve.CurveTable=nil;value.Curve.RowName=FName('None')
            assert(effect.DurationPolicy==0 and mod.ModifierOp==0 and mod.ModifierMagnitude.MagnitudeCalculationType==0,
                'instant additive Shachi effect readback differs')
            self.costEffect=N.ref(effect)
            local invulnerable=assert(N.resolve(self.template),'dodge effect template unavailable')
            local defaults=invulnerable:GetCDO()
            assert(N.valid(defaults),'dodge effect defaults unavailable')
            local protection=StaticConstructObject(invulnerable,c.asc,FName('None'),EObjectFlags.RF_Transient,0,false,false,defaults)
            assert(N.valid(protection)and not N.sameRef(N.ref(defaults),protection)
                and N.sameRef(N.ref(c.asc),protection:GetOuter()),'private dodge effect ownership mismatch')
            protection.DurationPolicy=2
            protection.DurationMagnitude.MagnitudeCalculationType=0
            local duration=protection.DurationMagnitude.ScalableFloatMagnitude
            duration.Value=.10;duration.Curve.CurveTable=nil;duration.Curve.RowName=FName('None')
            assert(protection.DurationPolicy==2 and duration.Value==.10,'dodge duration readback differs')
            self.effect=N.ref(protection)
        end)
        if not ok then self.prepareFailed=true;report(why)end
    end
    local function ordinary(bullet)
        local ok,kind=pcall(function()
            local action=N.object(bullet:GetSourceAction())
            if N.valid(action)then return action.DeflectBulletType or action['Deflect Bullet Type']end
        end)
        if ok and kind~=nil and kind~=0 and kind~=1 then return false end
        local fn=N.find('/Script/SGameCombatSystem.BulletInterface:HasMatchingTag')
        if not fn then return false end
        for _,name in ipairs(EXCLUDED)do
            if fn(bullet,{TagName=FName('Bullet.Tag.Feature.Deflect.'..name)},false)then return false end
        end
        for _,name in ipairs({'Damage.Feature.ElementalConvert.FogTick','Damage.Feature.ElementalConvert.GroundTick'})do
            if fn(bullet,{TagName=FName(name)},false)then return false end
        end
        return true
    end
    local function begin(module,target)
        module=N.object(module);target=N.object(target)
        local lease=s.active
        if lease then
            if N.sameRef(lease.module,module)and N.sameRef(lease.pawn,target)then lease.depth=lease.depth+1 end
            return
        end
        if not stance.rawGuard or not s.ready then return end
        local c=N.context()
        if not c or not s:shouldYield(c)or not N.sameRef(N.ref(c.pawn),target)
            or has(c,INVULNERABLE)then return end
        if not N.valid(module)or not N.valid(module:GetClass())
            or N.path(module:GetClass())~='/Script/PBZCombatAsset.PBZ_BulletAttackModule'then return end
        local bullet=N.object(module.Bullet)
        if not N.valid(bullet)or not ordinary(bullet)then return end
        local source=N.object(bullet.BulletSourceAbility)
        local attacker=N.object(bullet.BulletOwnerAvatar)
        if not N.valid(source)or type(source.ActivationCount)~='number'or not N.valid(attacker)
            or N.sameRef(N.ref(c.pawn),attacker)or not N.sameRef(N.ref(c.world),attacker:GetWorld())then return end
        local factions=N.find('/Script/SGameCombatSystem.Default__FactionUtils')
        if not factions or factions:GetFactionRelation(attacker,c.pawn)~=2 then return end
        local maximum=c.pawn.AttributeSetBase.Shachi_Max.CurrentValue
        local before=shachi(c)
        if not finite(maximum)or maximum<=0 or not finite(before)then return end
        local cost=maximum*.05
        local previous=s.recent
        local duplicate=previous and previous.scope==c.scope and N.sameRef(previous.bullet,bullet)
            and N.sameRef(previous.source,source)and previous.activation==source.ActivationCount
            and c.now>=previous.time and c.now-previous.time<=.15
        if not duplicate and before+.000001<cost then return end
        local present=not duplicate and dodge:prepareSidestep(c,attacker)or nil
        if not duplicate and not present then return end
        local effect=N.resolve(s.effect)
        if not effect then return end
        lease={module=N.ref(module),pawn=N.ref(c.pawn),asc=N.ref(c.asc),scope=c.scope,depth=1,
            health=c.pawn.AttributeSetBase.Health.CurrentValue,reactions=reactions(c),before=before,cost=duplicate and 0 or cost,
            bullet=N.ref(bullet),source=N.ref(source),activation=source.ActivationCount,time=c.now,present=present,
            dodgeBefore=c.asc:GetGameplayTagCount({TagName=FName(DODGE_TAG)})}
        s.active=lease
        local handle=c.asc:BP_ApplyGameplayEffectToSelf(effect,1,c.asc:MakeEffectContext())
        if not handle or type(handle.Handle)~='number'or handle.Handle<0 then s.active=nil;return end
        lease.handle={Handle=handle.Handle,bPassedFiltersAndWasExecuted=handle.bPassedFiltersAndWasExecuted}
        if c.asc:GetGameplayTagCount({TagName=FName(DODGE_TAG)})<=lease.dodgeBefore then
            release(lease);s.active=nil;return
        end
        if lease.cost>0 then
            local ok,why=pcall(change,c,-cost)
            lease.paid=math.max(0,before-shachi(c))
            if not ok then
                release(lease);s.active=nil
                if lease.paid>0 then change(c,lease.paid)end
                report(why);return
            end
        end
    end
    local function finish(module,target)
        local lease=s.active
        if not lease or not N.sameRef(lease.module,N.object(module))or not N.sameRef(lease.pawn,N.object(target))then return end
        lease.depth=lease.depth-1;if lease.depth>0 then return end
        release(lease);s.active=nil
        local c=N.context()
        if not c or c.scope~=lease.scope or not N.sameRef(lease.pawn,c.pawn)then return end
        if c.pawn.AttributeSetBase.Health.CurrentValue<lease.health or reactions(c)>lease.reactions then
            if lease.paid and lease.paid>0 then change(c,lease.paid)end
            report('native incoming hit was not evaded; observed Shachi cost refunded');return
        end
        if not lease.present then return end
        s.recent=lease
        s.serial=s.serial+1
        if s.serial<=6 then
            N.log(('AUTO SIDESTEP protected serial=%d cost=%.6f shachi=%.6f->%.6f'):format(s.serial,lease.cost,lease.before,shachi(c)))
        end
        ExecuteInGameThreadWithDelay(1,function()
            local ok,played=pcall(lease.present)
            if not ok or not played then report('sidestep presentation unavailable after native hit')end
        end)
    end
    function s:install()
        if not N.resolve(self.template)then
            local effect=asset(EFFECT)
            if not effect then return false end
            self.template=N.ref(effect)
        end
        for _,name in ipairs({'DealDamageToAvatar','DealDamageCustom'})do
            local path=ATTACK..name
            if not self.hooks[path]then
                local fn=N.find(path)
                if not fn or (fn:GetFunctionFlags()&0x400)==0 then return false end
                local function safe(callback)
                    return function(...)
                        local ok,why=pcall(callback,...)
                        if not ok then report(why);if s.active then pcall(release,s.active)end end
                    end
                end
                local pre=safe(function(module,target,_,_,cause)
                    if name=='DealDamageCustom'then
                        local data=N.unwrap(cause)
                        if data and data.TagName then
                            local tag=N.text(data.TagName)
                            if tag:find('Damage.Cause.Deflect',1,true)==1 then return end
                        end
                    end
                    begin(module,target)
                end)
                local post=safe(finish)
                RegisterHook(path,pre,post);self.hooks[path]={pre,post}
            end
        end
        self.ready=true;return true
    end
    return s
end
return M
