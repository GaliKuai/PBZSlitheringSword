-- Presentation on the local native ordinary dodge. Never creates invulnerability
-- or perfect-dodge events; those remain owned by BP_PlayerDodge_Base.
local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/'
local BASE='/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:'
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
        restore(self.cast);self.cast=nil;self.scope=nil;self.nextSide='left'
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
    function s:preload(c)
        self.preparedMontage=N.ref(dodge:createStanceMontage(c,self.nextSide))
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
        self.cast={ability=N.ref(ability),activation=ability.ActivationCount,scope=c.scope,side=self.nextSide}
        stance:dodgeStarted(ability)
        self.startReports=(self.startReports or 0)+1
        if self.startReports<=12 then
            N.log('MANUAL SIDESTEP native cast registered source='..tostring(source or 'activation_post')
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
        s.nextSide=r.side=='left'and'right'or'left'
        s.announced=(s.announced or 0)+1
        if s.announced<=12 then
            N.log('MANUAL SIDESTEP native ordinary side='..r.side..' activation='..r.activation)
        end
    end
    function s:install()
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
