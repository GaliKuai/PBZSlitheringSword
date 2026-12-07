-- Presentation on the local native ordinary dodge. Never creates invulnerability
-- or perfect-dodge events; those remain owned by BP_PlayerDodge_Base.
local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/'
local BASE='/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:'
local COST='/PBZCombatAsset/Prototypes/Abilities/Base/GE/GE_Cost_Shachi_ToZero.GE_Cost_Shachi_ToZero_C'
local GAS='/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'
local MAKE_SPEC='/Script/GameplayAbilities.AbilitySystemBlueprintLibrary:MakeSpecHandle'
local CLASSES={}
for _,p in ipairs({'SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword',
    'Common/GA_Hun_AdvancedDash_Continuous_02_Common','Common/GA_Hun_AdvancedDash_Continuous_03_Common'})do
    CLASSES[ROOT..p..'.'..p:match('[^/]+$')..'_C']=true
end
-- Exact montage rows in retained offline timelines. No action-table search.
local ROWS={Backward=1,Forward=5,Leftward=5,Rightward=5,NonRot=1,
    Roll_B=3,Roll_F=1,Roll_L=3,Roll_R=3,Short_B=1,Short_F=5,Short_L=1,Short_R=1,Short_NonRot=1}
local STOCK={Backward='AM_Hun_Tang_Dodge_B',Forward='AM_Hun_Tang_Dash_F',Leftward='AM_Hun_Tang_Dodge_L',
    Rightward='AM_Hun_Tang_Dodge_R',NonRot='Hun_Tang_Dash_BS_Montage',Roll_B='AM_Hun_Tang_Roll_B',
    Roll_F='AM_Hun_Tang_Roll_F',Roll_L='AM_Hun_Tang_Roll_L',Roll_R='AM_Hun_Tang_Roll_R'}
local function finite(x)return type(x)=='number'and x==x and math.abs(x)<math.huge end
function M.new(N,stance,dodge)
    local s={hooks={},nextSide='left'}
    local function owns(c,a)
        return c and N.valid(a)and N.valid(a:GetClass())and CLASSES[N.path(a:GetClass())]
            and N.sameRef(N.ref(c.pawn),a:GetAvatarActorFromActorInfo())
    end
    function s:isOrdinary(a)return N.valid(a)and N.valid(a:GetClass())and CLASSES[N.path(a:GetClass())]==true end
    local function restore(r)
        if not r or not r.patch then return end
        local p=r.patch;local action=N.resolve(p.action)
        if action and N.sameRef(p.replacement,N.object(action.MontageToPlay))then
            local original=assert(N.resolve(p.original),'original dodge montage expired during restore')
            action.MontageToPlay=original
            assert(N.sameRef(p.original,N.object(action.MontageToPlay)),'native dodge montage restore differs')
        end
        r.patch=nil
    end
    function s:reset()
        restore(self.cast);self.cast=nil;self.scope=nil;self.cost=nil;self.nextSide='left'
        self.preparedMontage=nil;self.preparedSide=nil
    end
    function s:update(c)
        if not c or not c.alive or self.scope~=c.scope or self.time and c.now<self.time then
            self:reset();self.scope=c and c.alive and c.scope or nil
        end
        self.time=c and c.now
        local r=self.cast;local a=r and N.resolve(r.ability)
        if r and (not a or not a.bIsActive or a.ActivationCount~=r.activation)then restore(r);self.cast=nil end
    end
    function s:prepare(c)
        self:update(c)
        if N.resolve(self.cost)then return true end
        local cls=N.find(COST)or LoadAsset(COST)
        assert(N.valid(cls),'stance dodge cost class unavailable')
        local original=cls:GetCDO()
        assert(N.valid(original)and #original.Modifiers==1 and #original.GEComponents==0,'stance dodge cost layout differs')
        local source=N.unwrap(original.Modifiers[1]);assert(N.text(source.Attribute.AttributeName)=='Shachi','cost attribute differs')
        local effect=StaticConstructObject(cls,c.asc,FName('None'),EObjectFlags.RF_Transient,0,false,false,original)
        assert(N.valid(effect)and not N.sameRef(N.ref(original),effect)
            and N.sameRef(N.ref(c.asc),effect:GetOuter()),'stance dodge cost ownership differs')
        local mod=N.unwrap(effect.Modifiers[1])
        assert(mod:GetStructAddress()~=source:GetStructAddress(),'stance dodge cost shares original modifier')
        effect.DurationPolicy=0;mod.ModifierOp=0;mod.ModifierMagnitude.MagnitudeCalculationType=0
        local value=mod.ModifierMagnitude.ScalableFloatMagnitude
        value.Value=0;value.Curve.CurveTable=nil;value.Curve.RowName=FName('None')
        assert(effect.DurationPolicy==0 and mod.ModifierOp==0 and mod.ModifierMagnitude.MagnitudeCalculationType==0,
            'stance dodge cost definition readback differs')
        self.cost=N.ref(effect)
        return true
    end
    function s:affordable(c)
        local max=c.pawn.AttributeSetBase.Shachi_Max.CurrentValue
        local balance=c.pawn.AttributeSetBase.Shachi.CurrentValue
        return finite(max)and max>0 and finite(balance)and balance+.000001>=max*.05
    end
    function s:preload(c)
        self.preparedMontage=N.ref(dodge:createStanceMontage(c,self.nextSide))
        self.preparedSide=self.nextSide
    end
    local function applyCost(c,delta)
        assert(not s.pendingCost,'recursive stance dodge cost')
        local effect=assert(N.resolve(s.cost),'stance dodge cost not prepared')
        local value=N.unwrap(effect.Modifiers[1]).ModifierMagnitude.ScalableFloatMagnitude
        value.Value=delta
        assert(math.abs(value.Value-delta)<.00001,'stance dodge cost magnitude differs')
        local gas=assert(N.find(GAS),'stance dodge spec library unavailable')
        local request={effect=N.ref(effect),pawn=N.ref(c.pawn),asc=N.ref(c.asc),scope=c.scope}
        s.pendingCost=request
        local ok,why=pcall(function()gas:MakeSpecHandle(effect,c.pawn,c.pawn,1)end)
        s.pendingCost=nil
        assert(ok,why)
        assert(request.called,'stance dodge native spec post hook did not run')
        assert(request.ok,request.error)
    end
    local function charge(c,r)
        assert(s:affordable(c),'stance dodge Shachi below 5%')
        local max=c.pawn.AttributeSetBase.Shachi_Max.CurrentValue
        local before=c.pawn.AttributeSetBase.Shachi.CurrentValue
        local ok,why=pcall(applyCost,c,-max*.05)
        local after=c.pawn.AttributeSetBase.Shachi.CurrentValue
        r.paid=finite(after)and math.max(0,before-after)or nil
        assert(ok,why)
        assert(finite(after)and math.abs(before-after-max*.05)<.002,
            ('stance dodge 5%% Shachi delta differs before=%s after=%s expected=%s'):format(tostring(before),tostring(after),tostring(max*.05)))
        return before-after
    end
    function s:started(ability,source)
        local c=N.context()
        if not c or not stance:retains(c)or not owns(c,ability)then return false end
        self:prepare(c)
        local r=self.cast
        if r and N.sameRef(r.ability,ability)and r.activation==ability.ActivationCount then return true end
        assert(self:affordable(c),'native stance dodge started without 5% Shachi')
        restore(r)
        self.cast={ability=N.ref(ability),activation=ability.ActivationCount,scope=c.scope,side=self.nextSide}
        stance:dodgeStarted(ability)
        self.startReports=(self.startReports or 0)+1
        if self.startReports<=12 then
            N.log('AUTO SIDESTEP native cast registered source='..tostring(source or 'activation_post')
                ..' activation='..tostring(ability.ActivationCount)..' class='..N.path(ability:GetClass()))
        end
        return true
    end
    local function timeline(context,rawTimeline)
        local ability=N.object(context)
        if not s:isOrdinary(ability)then return end
        local c=N.context();local t=N.object(rawTimeline)
        local r=s.cast
        -- Blueprint RegisterHook runs after K2_ActivateAbility's graph. The
        -- native timeline can start inside that graph, before the callback.
        -- Authenticate and register this cast in the native pre-hook itself.
        if not c or not c.alive or not owns(c,ability)or not stance:retains(c)then return end
        if not r or r.scope~=c.scope or not N.sameRef(r.ability,ability)or r.activation~=ability.ActivationCount then
            if not s:started(ability,'timeline_pre')then return end
            r=s.cast
        end
        if not r or r.patch or r.failed then return end
        if not c or not c.alive or c.scope~=r.scope or not owns(c,ability)
            or not N.sameRef(r.ability,ability)or ability.ActivationCount~=r.activation
            or not N.valid(t)or not N.sameRef(N.ref(ability),t:GetOuter())then return end
        local name=N.text(t:GetFName());local index=ROWS[name]
        assert(index and #t.Actions>=index,'ordinary dodge timeline layout differs')
        local row=N.unwrap(t.Actions[index]);local action=N.object(row.Action)
        assert(N.valid(action)and N.valid(action:GetClass())and N.path(action:GetClass())=='/Script/LegoAbility.LGAAction_PlayMontage'
            and N.sameRef(N.ref(t),action:GetOuter())and N.sameRef(r.ability,action:GetAbility()),'local dodge montage action ownership differs')
        local original=N.object(action.MontageToPlay)
        assert(N.valid(original),'original ordinary dodge montage unavailable')
        assert(not N.valid(N.object(action.OnBlendOutAction))and not N.valid(N.object(action.OnCompletedAction)),
            'ordinary dodge montage completion actions differ')
        local expected=STOCK[name]
        if expected then
            assert(N.path(original)=='/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/'..expected..'.'..expected,
                'ordinary dodge montage source differs')
        else
            assert(N.path(original):find('/HuaShira/Characters/EliteBoss/HorseCart/Hun/Dodge/',1,true)==1,
                'short ordinary dodge montage source differs')
        end
        local replacement=s.preparedSide==r.side and N.resolve(s.preparedMontage)
            or dodge:createStanceMontage(c,r.side)
        s.preparedMontage=nil;s.preparedSide=nil
        r.patch={action=N.ref(action),original=N.ref(original),replacement=N.ref(replacement)}
        action.MontageToPlay=replacement
        assert(N.sameRef(r.patch.replacement,N.object(action.MontageToPlay)),'stance dodge montage write rejected')
        -- All native timeline row times, tags, phases, cooldown, hit-dodge
        -- listener and ability/montage action rates remain untouched.
        r.paid=charge(c,r)
        s.nextSide=r.side=='left'and'right'or'left'
        s.announced=(s.announced or 0)+1
        if s.announced<=12 then
            N.log('AUTO SIDESTEP native ordinary side='..r.side..' cost='..tostring(r.paid)..' activation='..r.activation)
        end
    end
    function s:install()
        if not self.hooks[MAKE_SPEC]then
            local f=N.find(MAKE_SPEC);if not f or(f:GetFunctionFlags()&0x400)==0 then return false end
            RegisterHook(MAKE_SPEC,function()end,function(_,result,rawEffect,instigator,causer)
                local request=s.pendingCost;if not request then return end
                if not N.sameRef(request.effect,N.object(rawEffect))or not N.sameRef(request.pawn,N.object(instigator))
                    or not N.sameRef(request.pawn,N.object(causer))then return end
                s.pendingCost=nil;request.called=true
                request.ok,request.error=pcall(function()
                    local c=N.context();assert(c and c.alive and c.scope==request.scope
                        and N.sameRef(request.pawn,c.pawn)and N.sameRef(request.asc,c.asc),'stance dodge cost scope differs')
                    local spec=N.unwrap(result)
                    assert(spec:type()=='UScriptStruct','stance dodge spec lost native storage')
                    local gas=assert(N.find(GAS),'stance dodge spec library unavailable')
                    assert(N.sameRef(request.effect,gas:GetGameplayEffectFromSpecHandle(spec)),'stance dodge spec effect identity differs')
                    assert(gas:GetDurationPolicyFromGameplayEffectSpecHandle(spec)==0,'stance dodge spec is not Instant')
                    -- Data is unreflected: consume this native returned struct
                    -- within the post hook, never the lossy Lua return table.
                    c.asc:BP_ApplyGameplayEffectSpecToSelf(spec)
                end)
            end)
            self.hooks[MAKE_SPEC]=true
        end
        local eligibility=BASE..'K2_CanActivateAbility'
        if not self.hooks[eligibility]then
            local f=N.find(eligibility);if not f or(f:GetFunctionFlags()&0x400)~=0 then return false end
            RegisterHook(eligibility,function(context,rawInfo)
                local c=N.context();local a=N.object(context)
                if not c or not stance:retains(c)or not self:isOrdinary(a)then return end
                local info=N.unwrap(rawInfo)
                if not (info and N.sameRef(N.ref(c.pawn),N.object(info.AvatarActor)))and not owns(c,a)then return end
                if not self:affordable(c)then return false end
            end)
            self.hooks[eligibility]=true
        end
        local path='/Script/LegoAbility.LegoAbility:PlayTimeline'
        if not self.hooks[path]then
            local f=N.find(path);if not f or(f:GetFunctionFlags()&0x400)==0 then return false end
            RegisterHook(path,function(...)
                local ok,why=pcall(timeline,...)
                if not ok then
                    if s.cast then s.cast.failed=true end
                    pcall(restore,s.cast)
                    local c=N.context();local r=s.cast
                    if c and r and c.scope==r.scope and r.paid and r.paid>0 then
                        local refunded,reason=pcall(function()
                            local before=c.pawn.AttributeSetBase.Shachi.CurrentValue
                            applyCost(c,r.paid)
                            assert(math.abs(c.pawn.AttributeSetBase.Shachi.CurrentValue-before-r.paid)<.002,'stance dodge refund differs')
                            r.paid=0
                        end)
                        if not refunded then N.log('STANCE dodge refund failed: '..tostring(reason))end
                    end
                    N.log('STANCE dodge native presentation failed: '..tostring(why))
                end
            end,function()end)
            self.hooks[path]=true
        end
        local ending=BASE..'K2_OnEndAbility'
        if not self.hooks[ending]then
            local f=N.find(ending);if not f or(f:GetFunctionFlags()&0x400)~=0 then return false end
            RegisterHook(ending,function(context)
                local r=s.cast;local ability=N.object(context)
                if not r or not N.sameRef(r.ability,ability)or ability.ActivationCount~=r.activation then return end
                local ok,why=pcall(restore,r)
                if ok then s.cast=nil else N.log('STANCE dodge restore failed: '..tostring(why))end
            end)
            self.hooks[ending]=true
        end
        self.ready=true;return true
    end
    return s
end
return M
