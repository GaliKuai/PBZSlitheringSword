-- Presentation on the local native ordinary dodge. Never creates invulnerability
-- or perfect-dodge events; those remain owned by BP_PlayerDodge_Base.
local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/'
local BASE='/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:'
local PERFECT='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'
local APPLY='/Script/GameplayAbilities.GameplayAbility:BP_ApplyGameplayEffectToOwner'
local function finite(x)return type(x)=='number'and x==x and math.abs(x)<math.huge end
local CLASSES={}
for stage,p in ipairs({'SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword',
    'Common/GA_Hun_AdvancedDash_Continuous_02_Common','Common/GA_Hun_AdvancedDash_Continuous_03_Common'})do
    CLASSES[ROOT..p..'.'..p:match('[^/]+$')..'_C']=stage
end
-- Exact montage rows in retained offline timelines. No action-table search.
local ROWS={Backward=1,Forward=5,Leftward=5,Rightward=5,NonRot=1,
    Roll_B=3,Roll_F=1,Roll_L=3,Roll_R=3,Short_B=1,Short_F=5,Short_L=1,Short_R=1,Short_NonRot=1}
-- Continuous Common inherits all five dash timelines from Continuous Unarm.
-- Unlike the first dash, Backward/NonRot also play their montage in row 5.
local CONTINUOUS_ROWS={Backward=5,Forward=5,Leftward=5,Rightward=5,NonRot=5,
    Roll_B=3,Roll_F=1,Roll_L=3,Roll_R=3}
local CONTINUOUS={}
for stage=2,3 do
    local asset=('Hun_TangBlade_Dash_F_Continuous_%02d_Montage'):format(stage)
    CONTINUOUS[stage]='/HuaShira/Characters/Hero/Hero_Hun/Animation/Dash/'..asset..'.'..asset
end
local STOCK={Backward='AM_Hun_Tang_Dodge_B',Forward='AM_Hun_Tang_Dash_F',Leftward='AM_Hun_Tang_Dodge_L',
    Rightward='AM_Hun_Tang_Dodge_R',NonRot='Hun_Tang_Dash_BS_Montage',Roll_B='AM_Hun_Tang_Roll_B',
    Roll_F='AM_Hun_Tang_Roll_F',Roll_L='AM_Hun_Tang_Roll_L',Roll_R='AM_Hun_Tang_Roll_R'}
function M.new(N,stance,dodge,tuning,trace,pose)
    local s={hooks={},nextSide='left'}
    local function settings()return tuning and tuning:snapshot()or{slow=.7,blendOut=.18/.7}end
    local function owns(c,a)
        return c and N.valid(a)and N.valid(a:GetClass())and CLASSES[N.path(a:GetClass())]
            and N.sameRef(N.ref(c.pawn),a:GetAvatarActorFromActorInfo())
    end
    function s:isOrdinary(a)return N.valid(a)and N.valid(a:GetClass())and CLASSES[N.path(a:GetClass())]~=nil end
    local function restorePerfect(r)
        local p=r and r.perfect
        if not p or not p.restorePending then return end
        local c=N.context();local gas=assert(N.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'))
        local handle={Handle=p.handle}
        if not c or c.scope~=r.scope then return end
        if gas:GetActiveGameplayEffectRemainingDuration(c.pawn,handle)<=0 then p.restorePending=nil;return end
        assert((p.restoreAttempts or 0)<5,'perfect effect rollback retry limit; lease retained')
        p.restoreAttempts=(p.restoreAttempts or 0)+1
        local current=gas:GetActiveGameplayEffectStartTime(handle)
        assert(finite(current),'perfect effect start unavailable during rollback')
        if math.abs(current-p.start)>.0001 then
            assert(N.find('/Script/SGameUtils.Default__AbilityUtils')):ModifyActiveEffectStartTime(c.asc,handle,p.start-current)
        end
        assert(math.abs(gas:GetActiveGameplayEffectStartTime(handle)-p.start)<.001,'perfect effect rollback readback differs')
        p.restorePending=nil
    end
    local function restore(r)
        if not r then return end
        local ability=N.resolve(r.ability)
        local failures={}
        local function attempt(fn)local ok,why=pcall(fn);if not ok then failures[#failures+1]=tostring(why)end end
        attempt(function()
            if ability and r.invulnerable then
                local duration=ability['Invulnerable Duration'];assert(finite(duration),'dodge duration restore unavailable')
                if math.abs(duration-r.invulnerable.applied)<.00001 then
                    assert((r.invulnerable.restoreAttempts or 0)<5,'dodge duration restore retry limit; lease retained')
                    r.invulnerable.restoreAttempts=(r.invulnerable.restoreAttempts or 0)+1
                    ability['Invulnerable Duration']=r.invulnerable.original
                    assert(math.abs(ability['Invulnerable Duration']-r.invulnerable.original)<.00001,'dodge duration restore readback differs')
                end -- A foreign changed value is no longer ours to overwrite.
            end
            r.invulnerable=nil
        end)
        attempt(function()
            if not r.patch then return end
            local p=r.patch;local action=N.resolve(p.action)
            if action and N.sameRef(p.replacement,N.object(action.MontageToPlay))then
                local original=assert(N.resolve(p.original),'original dodge montage expired during restore')
                action.MontageToPlay=original
                assert(N.sameRef(p.original,N.object(action.MontageToPlay)),'native dodge montage restore differs')
            end
            r.patch=nil
        end)
        attempt(function()restorePerfect(r)end)
        attempt(function()if pose then pose:release(r)end end)
        assert(#failures==0,table.concat(failures,' | '))
    end
    function s:reset()
        if trace then trace:reset()end
        restore(self.cast);self.cast=nil;self.scope=nil;self.nextSide='left'
        self.preparedMontage=nil;self.preparedSide=nil;self.preparedTiming=nil
    end
    function s:update(c)
        if trace then trace:update(c)end
        if not c or not c.alive or self.scope~=c.scope or self.time and c.now<self.time then
            self:reset();self.scope=c and c.alive and c.scope or nil
        end
        self.time=c and c.now
        local r=self.cast;local a=r and N.resolve(r.ability)
        if r and r.perfect and r.perfect.restorePending then restorePerfect(r)end
        if r and (not a or not a.bIsActive or a.ActivationCount~=r.activation)then restore(r);self.cast=nil
        elseif pose and r and r.patch and not r.failed then
            local ok,why=pcall(function()
                if r.poseDisabled then pose:release(r)else pose:update(c,r,a)end
            end)
            if not ok then
                r.poseDisabled=true;pcall(pose.release,pose,r)
                if not r.poseError then r.poseError=true;N.log('STANCE return pose failed: '..tostring(why))end
            end
        end
    end
    function s:preload(c)
        if pose then
            local ok,why=pcall(pose.prepare,pose,c)
            if not ok and not self.posePrepareError then self.posePrepareError=true;N.log('STANCE return pose preload failed: '..tostring(why))end
        end
        self.preparedTiming=settings()
        self.preparedMontage=N.ref(dodge:createStanceMontage(c,self.nextSide,self.preparedTiming))
        self.preparedSide=self.nextSide
    end
    function s:started(ability,source)
        local c=N.context()
        if not c or not stance:retains(c)or not owns(c,ability)then return false end
        self:update(c)
        local r=self.cast
        if r and N.sameRef(r.ability,ability)and r.activation==ability.ActivationCount then return true end
        if not stance:consumeManualDodge(c)then return false end
        restore(r)
        self.cast={ability=N.ref(ability),activation=ability.ActivationCount,scope=c.scope,side=self.nextSide,timing=settings()}
        stance:dodgeStarted(ability)
        self.startReports=(self.startReports or 0)+1
        if self.startReports<=12 then
            N.log('MANUAL SIDESTEP native cast registered source='..tostring(source or 'activation_post')
                ..' activation='..tostring(ability.ActivationCount)..' class='..N.path(ability:GetClass()))
        end
        return true
    end
    local function timeline(context,rawTimeline,rawRate)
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
        if not r or r.failed then return end
        if not c or not c.alive or c.scope~=r.scope or not owns(c,ability)
            or not N.sameRef(r.ability,ability)or ability.ActivationCount~=r.activation
            or not N.valid(t)or not N.sameRef(N.ref(ability),t:GetOuter())then return end
        if r.patch then
            if r.rate and N.sameRef(r.rate.timeline,t)then rawRate:set(r.rate.applied)end
            return
        end
        local stage=CLASSES[N.path(ability:GetClass())]
        local name=N.text(t:GetFName());local index=(stage==1 and ROWS or CONTINUOUS_ROWS)[name]
        assert(index and #t.Actions>=index,'ordinary dodge timeline layout differs')
        local row=N.unwrap(t.Actions[index]);local action=N.object(row.Action)
        assert(N.valid(action)and N.valid(action:GetClass())and N.path(action:GetClass())=='/Script/LegoAbility.LGAAction_PlayMontage'
            and N.sameRef(N.ref(t),action:GetOuter())and N.sameRef(r.ability,action:GetAbility()),'local dodge montage action ownership differs')
        local original=N.object(action.MontageToPlay)
        assert(N.valid(original),'original ordinary dodge montage unavailable')
        assert(not N.valid(N.object(action.OnBlendOutAction))and not N.valid(N.object(action.OnCompletedAction)),
            'ordinary dodge montage completion actions differ')
        local expected=STOCK[name]
        if stage>1 and index==5 then
            assert(N.path(original)==CONTINUOUS[stage],
                'continuous dodge montage source differs: '..N.path(original))
        elseif expected then
            assert(N.path(original)=='/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/'..expected..'.'..expected,
                'ordinary dodge montage source differs: '..N.path(original))
        else
            assert(N.path(original):find('/HuaShira/Characters/EliteBoss/HorseCart/Hun/Dodge/',1,true)==1,
                'short ordinary dodge montage source differs')
        end
        local cached=s.preparedTiming
        local replacement=s.preparedSide==r.side and cached and cached.slow==r.timing.slow
            and cached.blendOut==r.timing.blendOut and N.resolve(s.preparedMontage)
            or dodge:createStanceMontage(c,r.side,r.timing)
        s.preparedMontage=nil;s.preparedSide=nil;s.preparedTiming=nil
        r.patch={action=N.ref(action),original=N.ref(original),replacement=N.ref(replacement)}
        action.MontageToPlay=replacement
        assert(N.sameRef(r.patch.replacement,N.object(action.MontageToPlay)),'stance dodge montage write rejected')
        local rate=N.unwrap(rawRate)
        assert(finite(rate)and rate>0,'native dodge timeline rate unavailable')
        local duration=ability['Invulnerable Duration']
        assert(finite(duration)and duration>0 and duration<=2,'native dodge invulnerable duration differs')
        r.invulnerable={original=duration,applied=duration/r.timing.slow}
        ability['Invulnerable Duration']=r.invulnerable.applied
        assert(math.abs(ability['Invulnerable Duration']-r.invulnerable.applied)<.00001,'dodge invulnerable duration write differs')
        -- Keep row coordinates intact and stretch their execution once. Native
        -- montage actions inherit this timeline rate; do not slow their asset twice.
        rawRate:set(rate*r.timing.slow)
        r.rate={timeline=N.ref(t),applied=rate*r.timing.slow}
        if trace then trace:presented(c,r)end
        s.nextSide=r.side=='left'and'right'or'left'
        s.announced=(s.announced or 0)+1
        if s.announced<=12 then
            N.log('MANUAL SIDESTEP native ordinary side='..r.side..' activation='..r.activation)
        end
    end
    function s:install()
        local evaded=BASE..'OnEvadeDamage'
        if trace and not self.traceReady and(self.traceAttempts or 0)<5 then
            self.traceAttempts=(self.traceAttempts or 0)+1
            local installed,why=pcall(function()
                local f=N.find(evaded);assert(f and(f:GetFunctionFlags()&0x400)==0,'trace event unavailable')
                RegisterHook(evaded,function(context,source,bullet,perfect)
                    local ok,reason=pcall(function()
                        local a=N.object(context)
                        if s:isOrdinary(a)then trace:evaded(N.context(),a,N.unwrap(perfect))end
                    end)
                    if not ok and not s.traceError then s.traceError=true;N.log('DODGE trace hook failed: '..tostring(reason))end
                end)
            end)
            if installed then self.hooks[evaded]=true;self.traceReady=true
            elseif not self.traceReported then self.traceReported=true;N.log('DODGE trace hook deferred: '..tostring(why))end
        end
        if not self.hooks[APPLY]then
            local f=N.find(APPLY);if not f or(f:GetFunctionFlags()&0x400)==0 then return false end
            RegisterHook(APPLY,function()end,function(context,result,rawClass)
                local r=s.cast;if not r or not r.patch or r.failed or r.perfect then return end
                local a=N.object(context);local cls=N.object(rawClass)
                if not N.sameRef(r.ability,a)or not owns(N.context(),a)or a.ActivationCount~=r.activation
                    or not N.valid(cls)or N.path(cls)~=PERFECT then return end
                local ok,why=pcall(function()
                    local c=N.context();assert(c and c.scope==r.scope,'perfect dodge scope differs')
                    local handle=N.unwrap(result)
                    assert(type(handle.Handle)=='number'and handle.Handle>=0,'perfect dodge effect handle unavailable')
                    local gas=assert(N.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'))
                    local duration=gas:GetActiveGameplayEffectTotalDuration(handle)
                    local remaining=gas:GetActiveGameplayEffectRemainingDuration(c.pawn,handle)
                    local start=gas:GetActiveGameplayEffectStartTime(handle)
                    assert(finite(duration)and duration>0 and duration<=2 and finite(remaining)and remaining>0,
                        'perfect dodge effect duration differs')
                    assert(finite(start),'perfect dodge effect start unavailable')
                    r.perfect={handle=handle.Handle,start=start,original=duration,extra=duration*(1/r.timing.slow-1),restorePending=true}
                    local utils=assert(N.find('/Script/SGameUtils.Default__AbilityUtils'))
                    utils:ModifyActiveEffectStartTime(c.asc,handle,r.perfect.extra)
                    local after=gas:GetActiveGameplayEffectRemainingDuration(c.pawn,handle)
                    assert(math.abs(after-remaining-r.perfect.extra)<.01,'perfect dodge extension readback differs')
                    r.perfect.restorePending=nil
                    N.log(('MANUAL SIDESTEP windows invulnerable=%g perfect=%g'):format(r.invulnerable.applied,duration/r.timing.slow))
                end)
                if not ok then
                    local restored,reason=pcall(restorePerfect,r)
                    N.log('STANCE perfect dodge extension failed: '..tostring(why))
                    if not restored then N.log('STANCE perfect dodge rollback failed: '..tostring(reason))end
                end
            end)
            self.hooks[APPLY]=true
        end
        local path='/Script/LegoAbility.LegoAbility:PlayTimeline'
        if not self.hooks[path]then
            local f=N.find(path);if not f or(f:GetFunctionFlags()&0x400)==0 then return false end
            RegisterHook(path,function(...)
                local ok,why=pcall(timeline,...)
                if not ok then
                    if s.cast then s.cast.failed=true end
                    pcall(restore,s.cast)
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
                if trace then trace:ended(N.context(),ability,r.activation)end
                local ok,why=pcall(restore,r)
                if ok then
                    s.cast=nil
                    stance:dodgeEnded(ability,r.activation)
                else N.log('STANCE dodge restore failed: '..tostring(why))end
            end)
            self.hooks[ending]=true
        end
        self.ready=true;return true
    end
    return s
end
return M
