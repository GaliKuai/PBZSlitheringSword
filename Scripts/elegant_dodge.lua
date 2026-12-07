local M={}
local BASE='/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:'
local ABILITIES='/PBZCombatAsset/ActorData/Players/Hun/Abilities/'
local DONORS='/PBZCombatAsset/ActorData/Players/Hun/Montage/SlitheringSword/Deflect/'
local STANCE_DONORS='/HuaShira/PBZSlitheringSword/Animations/'
local PERFECT='GameplayEvent.Actor.HitDodge.Target.Perfect'
local EXCLUDED={
    'Bullet.Tag.Feature.Deflect.RedEye','Bullet.Tag.Feature.Deflect.BlueEye','Bullet.Tag.Feature.Deflect.PowerAttack',
    'Bullet.Tag.Feature.Deflect.CanDodgeAfterDeflect','Bullet.Tag.Feature.Deflect.ImmediateDodgeAfterDeflect',
    'Bullet.Tag.Feature.Deflect.HoldDeflect','Damage.Feature.ElementalConvert.FogTick',
    'Damage.Feature.ElementalConvert.GroundTick',
}
local STAGES={}
for index,name in ipairs({'SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword',
    'Common/GA_Hun_AdvancedDash_Continuous_02_Common','Common/GA_Hun_AdvancedDash_Continuous_03_Common'}) do
    STAGES[ABILITIES..name..'.'..name:match('[^/]+$')..'_C']=index
end

local function finite(value)
    return type(value)=='number' and value==value and math.abs(value)<math.huge
end

local function side(x,y)
    if finite(x) and finite(y) and math.abs(x)>=.18 and math.abs(x)>math.abs(y) then
        return x<0 and 'left' or 'right'
    end
end

function M.new(N,onDodgeStarted)
    local self={hooks={},assets={}}
    local scope,cast
    local function matches(object,other)
        return N.valid(object) and N.valid(other) and object:GetAddress()==other:GetAddress()
    end
    local function updateScope(c)
        local id=c and c.alive and c.scope or nil
        if scope~=id or (cast and c and c.now<cast.time) then
            scope=id
            cast=nil
            self.assets={}
        end
    end
    function self:reset()
        scope=nil
        cast=nil
        self.assets={}
    end

    local function inputDirection(c)
        local stick={}
        local ok=pcall(function()c.pc:GetInputAnalogStickState(0,stick,stick)end)
        local x,y=stick.StickX,stick.StickY
        if ok and finite(x) and finite(y) and x*x+y*y>=.18*.18 then return side(x,y) end
        local driver=N.object(c.pawn:GetLocomotionDriverComponent())
        if not N.valid(driver) then return end
        local move=driver:GetCurrentMoveInputRaw()
        return side(move.Y,move.X)
    end

    local function activated(ability)
        if not N.valid(ability) then return end
        if onDodgeStarted and onDodgeStarted(ability)==true then return end
        local stage=STAGES[N.path(ability:GetClass())]
        if not stage then return end
        local c=N.context()
        if not c or not c.alive or not matches(ability:GetAvatarActorFromActorInfo(),c.pawn) then return end
        updateScope(c)
        cast=nil
        if not N.softSword(c) or type(ability.ActivationCount)~='number' then return end
        local direction=inputDirection(c)
        if direction then
            cast={ability=N.ref(ability),generation=ability.ActivationCount,
                time=c.now,stage=stage,side=direction}
        end
    end

    local function ordinary(bullet,pawn)
        if not N.valid(bullet) then return false end
        local tags=N.find('/Script/GameplayTags.Default__BlueprintGameplayTagLibrary')
        local getOwner=N.find('/Script/SGameCombatSystem.BulletInterface:GetOwnerAvatar')
        local getData=N.find('/Script/SGameCombatSystem.BulletInterface:GetData')
        local hasTag=N.find('/Script/SGameCombatSystem.BulletInterface:HasMatchingTag')
        local owner=getOwner and N.object(getOwner(bullet))
        if not (tags and getData and hasTag and N.valid(owner)) or matches(owner,pawn) then return false end
        local data=N.object(getData(bullet))
        if not N.valid(data) then return false end
        local ok,kind=pcall(function()
            local action=N.object(bullet:GetSourceAction())
            if N.valid(action) then return action.DeflectBulletType or action['Deflect Bullet Type'] end
        end)
        if ok and kind~=nil and kind~=0 and kind~=1 then return false end
        for _,name in ipairs(EXCLUDED) do
            local tag={TagName=FName(name)}
            if hasTag(bullet,tag,false) or tags:HasTag(data.BulletTags,tag,false) then return false end
        end
        return true
    end

    local function donor(c,direction,stanceNative)
        local key=(stanceNative and 'stance_'or'')..direction
        local saved=self.assets[key]
        local animation=saved and N.resolve(saved.ref)
        if animation then return animation,saved.length end
        local original
        if stanceNative then
            local stem='LS_CrescentStance_'..(direction=='left'and'L'or'R')
            local path=STANCE_DONORS..stem..'.'..stem
            original=N.find(path)
            if not N.valid(original)then
                -- New pak assets need a native soft reference; do not pass Lua tables
                -- to LoadAsset_Blocking or depend on asset-registry discovery.
                local k=assert(N.find('/Script/Engine.Default__KismetSystemLibrary'),'animation soft loader unavailable')
                local softPath=k:MakeSoftObjectPath(path)
                local softRef=k:Conv_SoftObjPathToSoftObjRef(softPath)
                assert(type(softRef)=='userdata','animation soft reference is not native')
                assert(N.text(k:Conv_SoftObjectReferenceToString(softRef))==path,'animation soft reference path differs')
                N.log('AUTO SIDESTEP KEY loading package side='..direction..' path='..path)
                original=k:LoadAsset_Blocking(softRef)
            end
            assert(N.valid(original),'baked animation load returned invalid: '..path)
            assert(N.valid(original:GetClass())and N.path(original:GetClass())=='/Script/Engine.AnimSequence',
                'baked animation class differs: '..tostring(N.path(original:GetClass())))
            local meshAsset=c.pawn.Mesh:GetSkinnedAsset()
            assert(N.valid(meshAsset),'player skeletal asset unavailable')
            local skeleton=N.object(meshAsset.Skeleton)
            assert(matches(N.object(original.Skeleton),skeleton),'baked animation skeleton differs from player mesh')
            local length=original:GetPlayLength()
            assert(finite(length)and math.abs(length-31/78)<.002,'baked animation length differs: '..tostring(length))
        else
        local stem='AM_Hun_SlitheringSword_DefenceNormal_'..(direction=='left' and 'B' or 'A')
        local path=DONORS..stem..'.'..stem
        local montage=N.find(path) or LoadAsset(path)
        if not N.valid(montage) or #montage.SlotAnimTracks~=1 then return end
        local slot=N.unwrap(montage.SlotAnimTracks[1])
        if N.text(slot.SlotName)~='DefaultSlot' or #slot.AnimTrack.AnimSegments~=1 then return end
        local segment=N.unwrap(slot.AnimTrack.AnimSegments[1])
        original=N.object(segment.AnimReference)
        if not N.valid(original) or segment.AnimStartTime~=0 or segment.AnimPlayRate~=1 or segment.LoopingCount~=1 then return end
        end
        local lib=N.find('/Script/SGameAI.Default__SGameAIFunctionLibrary')
        if not lib then
            if stanceNative then error('animation duplicate library unavailable')end
            return
        end
        animation=lib:DuplicateObject(original,c.pawn)
        if not N.valid(animation) or matches(animation,original) or not matches(animation:GetOuter(),c.pawn) then
            if stanceNative then error('baked animation private copy ownership differs')end
            return
        end
        animation.Notifies:Empty()
        animation.bEnableRootMotion=stanceNative==true
        animation.bForceRootLock=stanceNative~=true
        local length=animation:GetPlayLength()
        if #animation.Notifies~=0 or animation.bEnableRootMotion~=(stanceNative==true) or animation.bForceRootLock~=(stanceNative~=true)
            or not finite(length) or length<=0 then
            if stanceNative then error('baked animation private copy readback differs')end
            return
        end
        self.assets[key]={ref=N.ref(animation),length=length}
        if stanceNative then N.log('AUTO SIDESTEP baked crescent body and stance arms prepared side='..direction)end
        return animation,length
    end

    function self:prepareSidestep(c,attacker,previewDirection)
        updateScope(c)
        local preview=previewDirection=='left'or previewDirection=='right'
        local direction=preview and previewDirection or inputDirection(c)
        if not direction then
            local here,there=c.pawn:K2_GetActorLocation(),attacker:K2_GetActorLocation()
            local right=c.pawn:GetActorRightVector()
            local lateral=(there.X-here.X)*right.X+(there.Y-here.Y)*right.Y
            direction=lateral>0 and 'left'or'right'
        end
        local anim=N.valid(c.pawn.Mesh)and c.pawn.Mesh:GetAnimInstance()
        if not N.valid(anim)then return end
        local animation=donor(c,direction,true)
        if not animation then return N.log('AUTO SIDESTEP native animation unavailable side='..direction)end
        local actorRef,animRef,assetRef=N.ref(c.pawn),N.ref(anim),N.ref(animation)
        local ownerScope=c.scope
        return function()
            local current=N.context()
            if not current or not current.alive or current.scope~=ownerScope or (not preview and not N.softSword(current))
                or not N.sameRef(actorRef,current.pawn)then return false end
            local instance,asset=N.resolve(animRef),N.resolve(assetRef)
            if not instance or not asset then return false end
            -- Begin handing weight back to the live stance/locomotion pose
            -- before the truncated dodge clip ends; trigger=0 waits to the end.
            return N.valid(instance:PlaySlotAnimationAsDynamicMontage(asset,FName('FullBody'),.035,.18,.9,1,.18,0))
        end
    end

    -- Build without playing: the native dodge timeline keeps ownership of its
    -- montage, perfect-dodge listener, invulnerability and ability lifetime.
    function self:createStanceMontage(c,direction)
        updateScope(c)
        local animation=assert(donor(c,direction,true),'stance dodge animation unavailable')
        local factory=N.find('/Script/Engine.Default__AnimMontage')
        if not factory then
            local cls=N.find('/Script/Engine.AnimMontage')
            factory=N.valid(cls)and cls:GetCDO()
        end
        assert(N.valid(factory),'dynamic montage factory unavailable')
        local blendIn={Blend={BlendTime=.035,BlendOption=0},BlendMode=0}
        local blendOut={Blend={BlendTime=.18,BlendOption=0},BlendMode=0}
        local montage=factory:CreateSlotAnimationAsDynamicMontage_WithBlendSettings(
            animation,FName('FullBody'),blendIn,blendOut,.9,1,.18)
        assert(N.valid(montage),'native stance dodge montage creation failed')
        return montage
    end

    local function activeMontage(c,ability)
        local info=c.asc.LocalAnimMontageInfo
        if not info or not matches(N.object(info.AnimatingAbility),ability) then return end
        local anim=N.valid(c.pawn.Mesh) and c.pawn.Mesh:GetAnimInstance()
        if not N.valid(anim) then return end
        local stock=anim:GetCurrentActiveMontage()
        if matches(stock,N.object(info.AnimMontage)) then return anim,stock end
    end

    local function present(request)
        local c=N.context()
        updateScope(c)
        if request~=cast or not c or not c.alive or not N.softSword(c) then return end
        local ability=N.resolve(request.ability)
        if not ability or not ability.bIsActive or ability.ActivationCount~=request.generation then return end
        local anim,stock=activeMontage(c,ability)
        if not anim or not N.sameRef(request.stock,stock) then return end
        local animation,length=donor(c,request.side)
        if not animation then return N.log('DODGE side animation unavailable: '..request.side) end
        local rate=anim:Montage_GetEffectivePlayRate(stock)
        if not finite(rate) or rate<=0 then return end
        local remaining=(stock.SequenceLength-anim:Montage_GetPosition(stock))/rate
        if not finite(remaining) or remaining<=.035 then return end
        local replacement=anim:PlaySlotAnimationAsDynamicMontage(
            animation,FName('DefaultSlot'),.035,.10,math.max(1,length/remaining),1,0,0)
        if N.valid(replacement) then
            N.log('DODGE elegant sidestep side='..request.side..' stage='..request.stage)
        end
    end

    local function confirmed(ability,bullet)
        local request=cast
        if not request or request.stock or not N.sameRef(request.ability,ability)
            or ability.ActivationCount~=request.generation or not ability.bIsActive then return end
        local c=N.context()
        if not c or not c.alive or c.scope~=scope or not N.softSword(c)
            or c.now<request.time or c.now-request.time>.65 or not ordinary(bullet,c.pawn) then return end
        local _,stock=activeMontage(c,ability)
        if not stock then return end
        request.stock=N.ref(stock)
        ExecuteInGameThreadWithDelay(1,function()
            local ok,why=pcall(present,request)
            if not ok then N.log('DODGE animation skipped: '..tostring(why)) end
        end)
    end

    local function onEvent(ability,parameter)
        if not cast or cast.stock or not N.sameRef(cast.ability,ability) then return end
        local event=N.unwrap(parameter)
        if event and event.EventTag and N.text(event.EventTag.TagName)==PERFECT then
            local target=N.object(event.Target)
            if N.valid(target) and not matches(target,ability:GetAvatarActorFromActorInfo()) then return end
            confirmed(ability,N.object(event.OptionalObject))
        end
    end

    function self:install()
        local function hook(path,callback)
            if self.hooks[path] then return true end
            local fn=N.find(path)
            if not fn or (fn:GetFunctionFlags()&0x400)~=0 then return false end
            RegisterHook(path,function(context,...)
                local ok,why=pcall(callback,N.object(context),...)
                if not ok and self.lastError~=tostring(why) then
                    self.lastError=tostring(why)
                    N.log('DODGE hook skipped: '..self.lastError)
                end
            end)
            self.hooks[path]=true
            return true
        end
        local activation=hook(BASE..'K2_ActivateAbility',activated)
        local evade=hook(BASE..'OnEvadeDamage',function(ability,_,bullet,perfect)
            if N.unwrap(perfect)==true then confirmed(ability,N.object(bullet)) end
        end)
        local event=hook(BASE..'EventReceived_DE0795E84ADED85523B251A711345C31',onEvent)
        self.ready=activation and (evade or event)
        if self.ready and not self.announced then
            self.announced=true
            N.log('DODGE hooks ready: start and perfect evade')
        end
    end
    return self
end

return M
