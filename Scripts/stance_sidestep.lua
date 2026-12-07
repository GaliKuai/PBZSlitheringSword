-- Temporary unconditional enemy-hit preview: no stance/input/weapon/cost gates.
local M={}
local ATTACK='/Script/SGameCombatSystem.BulletAttackModule:'
local EFFECT='/PBZCombatAsset/Prototypes/GameplayEffects/GE_DodgeInvulnerable.GE_DodgeInvulnerable_C'
local DODGE_TAG='CharacterState.Stand.Invulnerable.Dodge'
function M.new(N,core,stance,dodge)
    local s={hooks={},serial=0}
    local function report(why)
        if s.lastError~=tostring(why)then s.lastError=tostring(why);N.log('AUTO SIDESTEP TEST failed: '..s.lastError)end
    end
    local function release(lease)
        if not lease.handle then return end
        local asc=N.resolve(lease.asc)
        if asc then
            local removed=asc:RemoveActiveGameplayEffect(lease.handle,-1)
            assert(removed or asc:GetGameplayTagCount({TagName=FName(DODGE_TAG)})<=lease.dodgeBefore,
                'test dodge protection removal rejected')
        end
        lease.handle=nil
    end
    function s:shouldYield(c)
        return self.ready and c and c.alive and self.scope==c.scope
    end
    function s:guardYielded()end
    function s:update(c)
        if self.active then
            local ok,why=pcall(release,self.active)
            if not ok then report(why);return end
            self.active=nil
        end
        if not c or not c.alive then self.scope=nil;self.effect=nil;self.recent=nil;return end
        if self.scope~=c.scope or self.lastTime and c.now<self.lastTime then
            self.scope=c.scope;self.effect=nil;self.recent=nil;self.prepareFailed=nil
        end
        self.lastTime=c.now
        if N.resolve(self.effect)or self.prepareFailed then return end
        local ok,why=pcall(function()
            local cls=assert(N.resolve(self.template),'test protection class unavailable')
            local original=cls:GetCDO()
            local effect=StaticConstructObject(cls,c.asc,FName('None'),EObjectFlags.RF_Transient,0,false,false,original)
            assert(N.valid(effect)and not N.sameRef(N.ref(original),effect)
                and N.sameRef(N.ref(c.asc),effect:GetOuter()),'test protection ownership mismatch')
            effect.DurationPolicy=2
            effect.DurationMagnitude.MagnitudeCalculationType=0
            local value=effect.DurationMagnitude.ScalableFloatMagnitude
            value.Value=.10;value.Curve.CurveTable=nil;value.Curve.RowName=FName('None')
            assert(effect.DurationPolicy==2 and type(value.Value)=='number'and math.abs(value.Value-.10)<.00001,
                'test protection duration differs')
            self.effect=N.ref(effect)
        end)
        if not ok then self.prepareFailed=true;report(why)end
    end
    local function begin(module,target)
        module=N.object(module);target=N.object(target)
        if s.active then
            if N.sameRef(s.active.module,module)and N.sameRef(s.active.pawn,target)then s.active.depth=s.active.depth+1 end
            return
        end
        if not s.ready then return end
        local c=N.context()
        if not c or not c.alive or c.scope~=s.scope or not N.sameRef(N.ref(c.pawn),target)then return end
        if not N.valid(module)or not N.valid(module:GetClass())
            or N.path(module:GetClass())~='/Script/PBZCombatAsset.PBZ_BulletAttackModule'then return end
        local bullet=N.object(module.Bullet)
        local attacker=N.valid(bullet)and N.object(bullet.BulletOwnerAvatar)
        if not N.valid(attacker)or N.sameRef(N.ref(c.pawn),attacker)
            or not N.sameRef(N.ref(c.world),attacker:GetWorld())then return end
        local factions=N.find('/Script/SGameCombatSystem.Default__FactionUtils')
        if not factions or factions:GetFactionRelation(attacker,c.pawn)~=2 then return end
        local previous=s.recent
        local duplicate=previous and previous.scope==c.scope and N.sameRef(previous.bullet,bullet)
            and c.now>=previous.time and c.now-previous.time<=.15
        local direction=math.random(2)==1 and'left'or'right'
        local present=not duplicate and dodge:prepareSidestep(c,attacker,direction)or nil
        local lease={module=N.ref(module),pawn=N.ref(c.pawn),asc=N.ref(c.asc),scope=c.scope,depth=1,
            bullet=N.ref(bullet),time=c.now,present=present,direction=direction,
            health=c.pawn.AttributeSetBase.Health.CurrentValue,
            dodgeBefore=c.asc:GetGameplayTagCount({TagName=FName(DODGE_TAG)})}
        s.active=lease
        local effect=N.resolve(s.effect)
        if effect then
            local handle=c.asc:BP_ApplyGameplayEffectToSelf(effect,1,c.asc:MakeEffectContext())
            if handle and type(handle.Handle)=='number'and handle.Handle>=0 then
                lease.handle={Handle=handle.Handle,bPassedFiltersAndWasExecuted=handle.bPassedFiltersAndWasExecuted}
            end
        end
        if not lease.handle then report('test protection unavailable; animation preview only')end
        if not duplicate and not present then report('test native animation unavailable')end
    end
    local function finish(module,target)
        local lease=s.active
        if not lease or not N.sameRef(lease.module,N.object(module))or not N.sameRef(lease.pawn,N.object(target))then return end
        lease.depth=lease.depth-1;if lease.depth>0 then return end
        release(lease);s.active=nil
        local c=N.context()
        if not c or not c.alive or c.scope~=lease.scope or not N.sameRef(lease.pawn,c.pawn)then return end
        if c.pawn.AttributeSetBase.Health.CurrentValue<lease.health then report('test protection did not prevent health loss')end
        if not lease.present then return end
        s.recent=lease;s.serial=s.serial+1
        if s.serial<=12 then N.log('AUTO SIDESTEP TEST preview serial='..s.serial..' side='..lease.direction..' cost=0')end
        ExecuteInGameThreadWithDelay(1,function()
            local ok,played=pcall(lease.present)
            if not ok or not played then report('test animation playback unavailable after hit')end
        end)
    end
    function s:install()
        if not N.resolve(self.template)then
            local effect=N.find(EFFECT)or LoadAsset(EFFECT)
            if N.valid(effect)then self.template=N.ref(effect)end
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
                    local data=N.unwrap(cause)
                    if name=='DealDamageCustom'and data and data.TagName
                        and N.text(data.TagName):find('Damage.Cause.Deflect',1,true)==1 then return end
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
