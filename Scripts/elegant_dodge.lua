local M={}
local STANCE_DONORS='/HuaShira/PBZSlitheringSword/Animations/'
local function finite(value)
    return type(value)=='number' and value==value and math.abs(value)<math.huge
end

function M.new(N,tuning)
    local self={assets={}}
    local scope
    local function matches(object,other)
        return N.valid(object) and N.valid(other) and object:GetAddress()==other:GetAddress()
    end
    local function updateScope(c)
        local id=c and c.alive and c.scope or nil
        if scope~=id then
            scope=id
            self.assets={}
        end
    end
    function self:reset()
        scope=nil
        self.assets={}
    end

    local function donor(c,direction)
        assert(direction=='left'or direction=='right','explicit animation direction required')
        local key=direction
        local saved=self.assets[key]
        local animation=saved and N.resolve(saved.ref)
        if animation then return animation,saved.length end
        local original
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
            N.log('MANUAL SIDESTEP KEY loading package side='..direction..' path='..path)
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
        local lib=N.find('/Script/SGameAI.Default__SGameAIFunctionLibrary')
        assert(lib,'animation duplicate library unavailable')
        animation=lib:DuplicateObject(original,c.pawn)
        if not N.valid(animation) or matches(animation,original) or not matches(animation:GetOuter(),c.pawn) then
            error('baked animation private copy ownership differs')
        end
        animation.Notifies:Empty()
        animation.bEnableRootMotion=true
        animation.bForceRootLock=false
        local length=animation:GetPlayLength()
        if #animation.Notifies~=0 or animation.bEnableRootMotion~=true or animation.bForceRootLock~=false
            or not finite(length) or length<=0 then
            error('baked animation private copy readback differs')
        end
        self.assets[key]={ref=N.ref(animation),length=length}
        N.log('MANUAL SIDESTEP baked crescent body and stance arms prepared side='..direction)
        return animation,length
    end

    function self:preparePreview(c,previewDirection)
        updateScope(c)
        assert(previewDirection=='left'or previewDirection=='right','explicit preview direction required')
        local direction=previewDirection
        local anim=N.valid(c.pawn.Mesh)and c.pawn.Mesh:GetAnimInstance()
        if not N.valid(anim)then return end
        local animation=donor(c,direction)
        if not animation then return N.log('MANUAL SIDESTEP native animation unavailable side='..direction)end
        local actorRef,animRef,assetRef=N.ref(c.pawn),N.ref(anim),N.ref(animation)
        local ownerScope=c.scope
        local timing=tuning and tuning:snapshot()or{slow=.7,blendOut=.18/.7}
        return function()
            local current=N.context()
            if not current or not current.alive or current.scope~=ownerScope
                or not N.sameRef(actorRef,current.pawn)then return false end
            local instance,asset=N.resolve(animRef),N.resolve(assetRef)
            if not instance or not asset then return false end
            -- Begin handing weight back to the live stance/locomotion pose
            -- before the truncated dodge clip ends; trigger=0 waits to the end.
            return N.valid(instance:PlaySlotAnimationAsDynamicMontage(asset,FName('FullBody'),.035,timing.blendOut,.9*timing.slow,1,.18,0))
        end
    end

    -- Build without playing: the native dodge timeline keeps ownership of its
    -- montage, perfect-dodge listener, invulnerability and ability lifetime.
    function self:createStanceMontage(c,direction,timing)
        updateScope(c)
        timing=timing or tuning and tuning:snapshot()or{slow=.7,blendOut=.18/.7}
        local animation=assert(donor(c,direction),'stance dodge animation unavailable')
        local factory=N.find('/Script/Engine.Default__AnimMontage')
        if not factory then
            local cls=N.find('/Script/Engine.AnimMontage')
            factory=N.valid(cls)and cls:GetCDO()
        end
        assert(N.valid(factory),'dynamic montage factory unavailable')
        local blendIn={Blend={BlendTime=.035,BlendOption=0},BlendMode=0}
        local blendOut={Blend={BlendTime=timing.blendOut,BlendOption=0},BlendMode=0}
        local montage=factory:CreateSlotAnimationAsDynamicMontage_WithBlendSettings(
            animation,FName('FullBody'),blendIn,blendOut,.9,1,.18)
        assert(N.valid(montage),'native stance dodge montage creation failed')
        return montage
    end

    return self
end

return M
