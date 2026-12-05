local M={}
local ATTACK='/Script/SGameCombatSystem.BulletAttackModule:'
local DEFLECT='/PBZDeflectSystem/BPL_DeflectUtils.BPL_DeflectUtils_C:Play Impact'
local EFFECT='/PBZCombatAsset/Prototypes/GameplayEffects/GE_DodgeInvulnerable.GE_DodgeInvulnerable_C'
local INVULNERABLE='CharacterState.Stand.Invulnerable'
local DODGE_TAG=INVULNERABLE..'.Dodge'
local COST=50
local BLOCK_RESULTS={
    ['Deflect.Result.Normal']=true,
    ['Deflect.Result.Great']=true,
    ['Deflect.Result.Perfect']=true,
    ['Deflect.Result.PerfectCounter']=true,
}

function M.new(N,core,dodge)
    local s={hooks={},guarded={},guardSlots={},guardIndex=0}
    local function tag(name)return {TagName=FName(name)}end
    local function candidate()
        if not core.scope then return end
        local c=N.context()
        if c and c.alive and c.scope==core.scope and N.softSword(c) then return c end
    end
    local function bulletIdentity(bullet)
        local ability=N.object(bullet.BulletSourceAbility)
        if not N.valid(ability) or type(ability.ActivationCount)~='number' then return end
        local owner=N.object(bullet.BulletOwnerAvatar)
        if N.valid(owner) then
            return bullet:GetAddress()..'/'..ability:GetAddress()..'/'..ability.ActivationCount,owner
        end
    end
    function s:guard(ability,rawResult)
        if core.energy<=0 then return end
        local c=candidate()
        if not c or not N.valid(ability) or not N.sameRef(N.ref(c.pawn),ability:GetAvatarActorFromActorInfo()) then return end
        local result=N.unwrap(rawResult)
        if not N.sameRef(N.ref(c.pawn),N.object(result.DefenderAvatar)) then return end
        if not BLOCK_RESULTS[N.text(result.DeflectResult.TagName)] then return end
        local bullet=N.object(result.SourceBullet)
        if not N.valid(bullet) then return end
        local key=bulletIdentity(bullet)
        if not key then return end
        self.guardIndex=self.guardIndex%16+1
        local expired=self.guardSlots[self.guardIndex]
        if expired and self.guarded[expired.key]==expired then self.guarded[expired.key]=nil end
        local guard={key=key,scope=c.scope,generation=core.generation,time=c.now}
        self.guardSlots[self.guardIndex]=guard
        self.guarded[key]=guard
    end
    local function recentlyGuarded(c,key)
        local guard=s.guarded[key]
        return guard and guard.scope==c.scope and guard.generation==core.generation
            and guard.time<=c.now and c.now-guard.time<=.15
    end
    local function release(lease)
        if not lease.handle then return end
        if N.valid(lease.asc) then
            local removed=lease.asc:RemoveActiveGameplayEffect(lease.handle,-1)
            if not removed and lease.asc:GetGameplayTagCount(tag(DODGE_TAG))>lease.dodgeBefore then
                error('native dodge effect removal rejected')
            end
        end
        lease.handle=nil
    end
    local function failed(why)
        if s.lastError~=tostring(why) then
            s.lastError=tostring(why)
            N.log('AUTO DODGE error: '..s.lastError)
        end
    end
    local function reactionCount(asc)
        return asc:GetGameplayTagCount(tag('CharacterState.Hitreact.Phase.Act'))
            +asc:GetGameplayTagCount(tag('CharacterState.Hitreact.Phase.Combo'))
            +asc:GetGameplayTagCount(tag('CharacterState.Stand.Break'))
    end
    local function start(hookPath,module,target)
        if s.active then
            local lease=s.active
            if lease.hook==hookPath and N.sameRef(lease.module,N.object(module))
                and N.sameRef(lease.pawn,N.object(target)) then lease.depth=lease.depth+1 end
            return
        end
        if not s.ready or not s.effect or (core.energy<=0 and not s.lastHit) then return end
        local c=candidate()
        if c and s.lastHit and (s.lastHit.generation~=core.generation or s.lastHit.time~=c.now) then
            s.lastHit=nil
        end
        if core.energy<=0 and not s.lastHit then return end
        if not c or not N.sameRef(N.ref(c.pawn),N.object(target)) then return end
        if c.asc:GetGameplayTagCount(tag(INVULNERABLE))>0
            or c.asc:GetGameplayTagCount(tag('CharacterState.AbilityState.InSpecialPerform'))>0 then return end
        module=N.object(module)
        if not N.valid(module) or N.path(module:GetClass())~='/Script/PBZCombatAsset.PBZ_BulletAttackModule' then return end
        local bullet=N.object(module.Bullet)
        if not N.valid(bullet) then return end
        local key,attacker=bulletIdentity(bullet)
        if not key or N.sameRef(N.ref(c.pawn),attacker) or not N.sameRef(N.ref(c.world),attacker:GetWorld())
            or recentlyGuarded(c,key) then return end
        local factions=N.find('/Script/SGameCombatSystem.Default__FactionUtils')
        if not factions or factions:GetFactionRelation(attacker,c.pawn)~=2 then return end
        local effect=N.resolve(s.effect)
        if not effect then s.effect=nil;return end
        local previous=s.lastHit
        local duplicate=previous and previous.key==key and previous.generation==core.generation and previous.time==c.now
        if not duplicate and core.energy<=0 then return end
        local present
        if not duplicate then
            present=dodge:prepareSidestep(c,attacker)
            if not present then return end
        end
        local lease={hook=hookPath,module=N.ref(module),pawn=N.ref(c.pawn),scope=c.scope,depth=1,
            key=key,time=c.now,generation=core.generation,asc=c.asc,health=c.pawn.AttributeSetBase.Health.CurrentValue,
            reaction=reactionCount(c.asc),dodgeBefore=c.asc:GetGameplayTagCount(tag(DODGE_TAG)),present=present}
        s.active=lease
        local handle=c.asc:BP_ApplyGameplayEffectToSelf(effect,1,c.asc:MakeEffectContext())
        if not handle or type(handle.Handle)~='number' or handle.Handle<0 then s.active=nil;return end
        lease.handle={Handle=handle.Handle,bPassedFiltersAndWasExecuted=handle.bPassedFiltersAndWasExecuted}
        lease.protected=c.asc:GetGameplayTagCount(tag(DODGE_TAG))>lease.dodgeBefore
    end
    local function finish(hookPath,module,target)
        local lease=s.active
        if not lease or lease.hook~=hookPath or not N.sameRef(lease.module,N.object(module))
            or not N.sameRef(lease.pawn,N.object(target)) then return end
        lease.depth=lease.depth-1
        if lease.depth>0 then return end
        local pawn=N.resolve(lease.pawn)
        release(lease)
        s.active=nil
        if not pawn or core.scope~=lease.scope or core.generation~=lease.generation or not lease.protected then return end
        local after=pawn.AttributeSetBase.Health.CurrentValue
        local reactionAfter=reactionCount(lease.asc)
        if after<lease.health or reactionAfter>lease.reaction then
            N.log(('AUTO DODGE native hit still applied health=%g->%g reaction=%d->%d'):format(
                lease.health,after,lease.reaction,reactionAfter))
            return
        end
        if not lease.present then return end
        s.lastHit={key=lease.key,time=lease.time,generation=lease.generation}
        local before=core.energy
        core.energy=math.max(0,before-COST)
        N.log(('AUTO DODGE protected hit energy=%g->%g'):format(before,core.energy))
        ExecuteInGameThreadWithDelay(1,function()
            local ok,why=pcall(lease.present)
            if not ok then failed(why) end
        end)
    end
    function s:cleanup()
        local lease=self.active
        if not lease then return end
        local ok,why=pcall(release,lease)
        if ok then self.active=nil else failed(why) end
    end
    function s:install()
        if not self.effect then
            local effect=N.find(EFFECT) or (type(LoadAsset)=='function' and LoadAsset(EFFECT))
            if not N.valid(effect) then return end
            self.effect=N.ref(effect)
        end
        if not self.hooks[DEFLECT] then
            local fn=N.find(DEFLECT)
            if not fn or (fn:GetFunctionFlags()&0x400)~=0 then return end
            RegisterHook(DEFLECT,function(_,ability,_,result)
                local ok,why=pcall(self.guard,self,N.object(ability),result)
                if not ok then failed(why) end
            end)
            self.hooks[DEFLECT]=true
        end
        local function hook(name)
            local path=ATTACK..name
            if self.hooks[path] then return true end
            local fn=N.find(path)
            if not fn or (fn:GetFunctionFlags()&0x400)==0 then return false end
            RegisterHook(path,function(module,target)
                local ok,why=pcall(start,path,module,target)
                if not ok then failed(why) end
            end,function(module,target)
                local ok,why=pcall(finish,path,module,target)
                if not ok then failed(why) end
            end)
            self.hooks[path]=true
            return true
        end
        local damage=hook('DealDamageToAvatar')
        local custom=hook('DealDamageCustom')
        self.ready=damage and custom
        if self.ready and not self.announced then
            self.announced=true
            N.log('AUTO DODGE incoming damage hooks ready')
        end
    end
    return s
end
return M
