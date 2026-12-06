-- Native protection owned by the current counter or its pursuit window.
local M={}
local DURATION=1.5
local DAMAGE_MULTIPLIER=.4
local COUNTER_FAILSAFE=30
local ENDURE_TAG='CharacterState.Hitreact.Endure.Stand.Abstract.Hun.ShachiAttack'
local DANCE_INVULNERABLE_TAG='CharacterState.Stand.Invulnerable.SpecialMove'
local DANCE_INVULNERABLE_EFFECT='/PBZCombatAsset/Prototypes/GameplayEffects/GE_PBZSpecialMoveInvulnerable.GE_PBZSpecialMoveInvulnerable_C'
local ATTRIBUTES={'TakenReductionMultiplier_Physical','TakenReductionMultiplier_Elemental'}
local EFFECT_PATH='/PBZCombatAsset/Config/AttributesModifyEffect/'
local function near(actual,expected,tolerance)
    return type(actual)=='number' and math.abs(actual-expected)<tolerance
end

function M.new(N,Spec)
    local s={}
    local function gas()
        return assert(N.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'))
    end
    local spec=Spec.new(N,gas)

    local function privateEffect(lease,name)
        local stem='GE_MA_'..name..'_0_Mul'
        local path=EFFECT_PATH..stem..'.'..stem
        local original=N.find(path)
        if not original and type(LoadAsset)=='function' then original=LoadAsset(path) end
        assert(N.valid(original),'missing effect for '..name)
        assert(original.DurationPolicy==2 and #original.GEComponents==0 and #original.Modifiers==1,
            'unexpected duration effect for '..name)
        local source=N.unwrap(original.Modifiers[1])
        local magnitude=source.ModifierMagnitude
        assert(N.text(source.Attribute.AttributeName)==name and source.ModifierOp==1
            and magnitude.MagnitudeCalculationType==3
            and N.text(magnitude.SetByCallerMagnitude.DataName)=='AttributeOpMagnitude',
            'unexpected modifier for '..name)

        local owner=lease.owner
        local effect=StaticConstructObject(original:GetClass(),owner.asc,FName('None'),
            EObjectFlags.RF_Transient,0,false,false,original)
        assert(N.valid(effect) and not N.sameRef(N.ref(original),effect)
            and N.sameRef(N.ref(owner.asc),effect:GetOuter()),'invalid private protection effect')
        assert(effect.DurationPolicy==2 and #effect.Modifiers==1,'invalid protection effect copy')
        local modifier=N.unwrap(effect.Modifiers[1])
        assert(modifier:GetStructAddress()~=source:GetStructAddress(),'protection effect shares modifier storage')
        modifier.ModifierOp=4 -- MultiplyCompound, including alongside other native multipliers.
        assert(modifier.ModifierOp==4 and source.ModifierOp==1,'compound modifier write failed')
        lease.effects[#lease.effects+1]=N.ref(effect)
        return effect
    end

    local function ownHandle(lease,handle,label)
        assert(type(handle.Handle)=='number' and handle.Handle>=0,'missing active effect handle: '..label)
        local owned={Handle=handle.Handle,bPassedFiltersAndWasExecuted=handle.bPassedFiltersAndWasExecuted}
        lease.handles[#lease.handles+1]=owned
        if lease.duration then
            assert(near(gas():GetActiveGameplayEffectTotalDuration(owned),lease.duration,.05),
                'unexpected protection duration: '..label)
        end
    end

    local function clear(self,key,reason)
        local lease=self[key]
        if not lease then return true end
        local owner=lease.owner
        local failures={}
        for index=#lease.handles,1,-1 do
            local handle=lease.handles[index]
            local ok,why=pcall(function()
                if not N.valid(owner.asc) then return end
                local removed=owner.asc:RemoveActiveGameplayEffect(handle,-1)
                if not removed and not lease.duration then
                    assert(gas():GetActiveGameplayEffectStackCount(handle)==0,'active invulnerability removal rejected')
                elseif not removed and N.valid(owner.pawn) then
                    assert(gas():GetActiveGameplayEffectRemainingDuration(owner.pawn,handle)<=0,
                        'active protection removal rejected')
                end
            end)
            if ok then table.remove(lease.handles,index) else failures[#failures+1]=tostring(why) end
        end
        if #failures>0 then
            local detail=table.concat(failures,' | ')
            lease.releaseRequested=true
            if lease.lastCleanupError~=detail then
                lease.lastCleanupError=detail
                N.log('PROTECTION cleanup failed: '..detail)
            end
            return false
        end
        self[key]=nil
        N.log('PROTECTION cleared: '..reason)
        return true
    end
    function s:clear(reason)
        return clear(self,'active',reason)
    end

    local function applyEndure(lease,tag)
        local combat=assert(N.find('/Script/PBZCombatAsset.Default__PBZCombatUtils'))
        local handle=combat:ApplyAbstractEndure(lease.owner.pawn,{TagName=FName(tag)},lease.duration)
        ownHandle(lease,handle,tag)
    end

    local function grant(self,c,duration,multiplier,counterId)
        if not self:clear('protection phase changed') then return false end
        local lease={owner=c,startedAt=c.now,untilTime=c.now+duration,duration=duration,
            counterId=counterId,effects={},handles={}}
        self.active=lease
        local ok,why=pcall(function()
            local attributes=c.pawn.AttributeSetBase
            local before={}
            for _,name in ipairs(ATTRIBUTES) do
                local attr=attributes[name]
                before[name]={base=attr.BaseValue,current=attr.CurrentValue}
            end
            for _,name in ipairs(ATTRIBUTES) do
                local effect=privateEffect(lease,name)
                spec.apply(effect,c.pawn,c.asc,multiplier,duration,function(handle)
                    ownHandle(lease,handle,name)
                end)
            end
            for _,name in ipairs(ATTRIBUTES) do
                local attr=attributes[name]
                assert(near(attr.BaseValue,before[name].base,.00001)
                    and near(attr.CurrentValue,before[name].current*multiplier,.0001),
                    'protection attribute readback failed: '..name)
            end
            applyEndure(lease,ENDURE_TAG)
        end)
        if not ok then
            self:clear('grant rolled back')
            N.log('PROTECTION failed: '..tostring(why))
            return false
        end
        N.log(string.format('PROTECTION granted: %s; ShachiAttack endure; physical and elemental taken x%g',
            counterId and 'perfect counter' or '1.5s pursuit window',multiplier))
        return true
    end
    function s:grant(c)
        return grant(self,c,DURATION,DAMAGE_MULTIPLIER)
    end
    function s:grantCounter(c,castId,multiplier)
        return grant(self,c,COUNTER_FAILSAFE,multiplier,castId)
    end
    function s:endCounter(castId)
        if self.active and self.active.counterId==castId then self:clear('counter ended')end
    end
    function s:grantDance(c,entry)
        if not clear(self,'dance','previous five-hit lease') then return false end
        local lease={owner=c,startedAt=c.now,entry=entry,handles={}}
        self.dance=lease
        local ok,why=pcall(function()
            local effect=N.find(DANCE_INVULNERABLE_EFFECT)
            if not effect and type(LoadAsset)=='function' then effect=LoadAsset(DANCE_INVULNERABLE_EFFECT) end
            assert(N.valid(effect),'native special-move invulnerability effect unavailable')
            local defaults=effect:GetCDO()
            assert(N.valid(defaults) and defaults.DurationPolicy==1 and defaults.StackingType==0,
                'unexpected native special-move invulnerability effect')
            local tag={TagName=FName(DANCE_INVULNERABLE_TAG)}
            local before=c.asc:GetGameplayTagCount(tag)
            ownHandle(lease,c.asc:BP_ApplyGameplayEffectToSelf(effect,1,c.asc:MakeEffectContext()),DANCE_INVULNERABLE_TAG)
            assert(c.asc:GetGameplayTagCount(tag)>before,'native invulnerability tag readback failed')
        end)
        if not ok then
            clear(self,'dance','five-hit grant rolled back')
            N.log('RED five-hit invulnerability failed: '..tostring(why))
            return false
        end
        N.log(('RED five-hit invulnerability granted activation=%d'):format(entry.activation))
        return true
    end
    function s:endDance(entry,reason)
        if self.dance and self.dance.entry==entry then clear(self,'dance',reason) end
    end

    local function update(self,c,key)
        local lease=self[key]
        if not lease then return end
        if lease.releaseRequested then clear(self,key,'retry pending removal');return end
        local invalid=not c or not c.alive or c.scope~=lease.owner.scope or c.now<lease.startedAt
        if not invalid and (not lease.untilTime or c.now<lease.untilTime) then return end
        clear(self,key,invalid and 'player or world changed' or 'expired')
    end
    function s:update(c)
        update(self,c,'active')
        update(self,c,'dance')
    end
    return s
end
return M
