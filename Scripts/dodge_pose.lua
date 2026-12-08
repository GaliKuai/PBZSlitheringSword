-- Fill only the visual gap after our dodge montage fades and before native
-- ability end. No GAS activation, tags, gameplay notifies or invulnerability.
local M={}
local STEM='Hun_SoftSword_Stance_Idle_Loop'
local PATH='/HuaShira/Animation/Hero/Hun/SH_Sources/SoftSword/Locomotion/Idle/'..STEM..'.'..STEM
function M.new(N,stance)
    local s={}
    function s:prepare(c)
        if self.scope==c.scope and N.resolve(self.asset)then return N.resolve(self.asset)end
        local original=N.find(PATH)
        if not N.valid(original)then
            local k=N.find('/Script/Engine.Default__KismetSystemLibrary');assert(N.valid(k),'return pose loader unavailable')
            local soft=k:Conv_SoftObjPathToSoftObjRef(k:MakeSoftObjectPath(PATH))
            assert(type(soft)=='userdata'and N.text(k:Conv_SoftObjectReferenceToString(soft))==PATH,'return pose soft path differs')
            original=k:LoadAsset_Blocking(soft)
        end
        assert(N.valid(original)and N.valid(original:GetClass())and N.path(original:GetClass())=='/Script/Engine.AnimSequence',
            'return pose animation unavailable')
        local mesh=c.pawn.Mesh;assert(N.valid(mesh),'return pose mesh unavailable')
        local skin=mesh:GetSkinnedAsset();assert(N.valid(skin),'return pose skeleton unavailable')
        local skeleton=N.object(skin.Skeleton)
        assert(N.valid(skeleton)and N.valid(N.object(original.Skeleton))
            and N.sameRef(N.ref(skeleton),N.object(original.Skeleton)),'return pose skeleton differs')
        assert(math.abs(original:GetPlayLength()-6.3)<.002,'return pose length differs')
        local lib=N.find('/Script/SGameAI.Default__SGameAIFunctionLibrary');assert(N.valid(lib),'return pose duplicate library unavailable')
        local copy=lib:DuplicateObject(original,c.pawn)
        assert(N.valid(copy)and not N.sameRef(N.ref(original),copy)and N.sameRef(N.ref(c.pawn),copy:GetOuter()),
            'return pose private copy owner differs')
        copy.Notifies:Empty();copy.bEnableRootMotion=false;copy.bForceRootLock=true
        assert(#copy.Notifies==0 and copy.bEnableRootMotion==false and copy.bForceRootLock==true,'return pose private readback differs')
        self.scope=c.scope;self.asset=N.ref(copy)
        return copy
    end
    function s:release(r)
        local p=r and r.poseLease;if not p then return end
        local anim=N.resolve(p.instance);local montage=N.resolve(p.montage)
        if anim and montage and N.sameRef(p.pawn,anim:GetOwningActor())then
            if not anim:Montage_GetIsStopped(montage)then
                assert((p.attempts or 0)<5,'return pose stop retry limit; lease retained')
                p.attempts=(p.attempts or 0)+1
                anim:Montage_Stop(p.blendOut,montage)
                assert(anim:Montage_GetIsStopped(montage),'return pose stop readback differs')
            end
        end
        r.poseLease=nil
    end
    function s:update(c,r,a)
        if not stance:canHoldDodgePose(c,a,r.activation)then self:release(r);return end
        local mesh=c.pawn.Mesh;assert(N.valid(mesh),'return pose mesh expired')
        local anim=mesh:GetAnimInstance()
        assert(N.valid(anim)and N.sameRef(N.ref(c.pawn),anim:GetOwningActor()),'return pose anim owner differs')
        local current=N.object(anim:GetCurrentActiveMontage())
        if r.poseLease then
            if not N.sameRef(r.poseLease.instance,anim)or not N.sameRef(r.poseLease.montage,current)then self:release(r)end
            return
        end
        if N.sameRef(r.patch.replacement,current)then r.sawDodgeMontage=true;return end
        if r.poseAttempted or not r.sawDodgeMontage or N.valid(current)then return end
        r.poseAttempted=true
        local asset=self:prepare(c)
        local factory=N.find('/Script/Engine.Default__AnimMontage');assert(N.valid(factory),'return pose montage factory unavailable')
        local blend={Blend={BlendTime=r.timing.blendOut,BlendOption=0},BlendMode=0}
        local montage=factory:CreateSlotAnimationAsDynamicMontage_WithBlendSettings(asset,FName('FullBody'),blend,blend,1,100,-1)
        assert(N.valid(montage),'return pose montage creation failed')
        local p={instance=N.ref(anim),montage=N.ref(montage),pawn=N.ref(c.pawn),blendOut=r.timing.blendOut}
        r.poseLease=p -- Register before a native call that can synchronously end an action.
        local duration=anim:Montage_Play(montage,1,0,0,false)
        assert(type(duration)=='number'and duration>0,'return pose play rejected')
        assert(r.poseLease==p and N.valid(a)and a.bIsActive and a.ActivationCount==r.activation,'return pose changed native dodge lifetime')
        assert(N.sameRef(p.montage,N.object(anim:GetCurrentActiveMontage())),'return pose montage play readback differs')
        self.reports=(self.reports or 0)+1
        if self.reports<=8 then N.log('MANUAL SIDESTEP return pose filled native-active gap activation='..tostring(r.activation))end
    end
    return s
end
return M
