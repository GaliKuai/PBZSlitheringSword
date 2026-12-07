return function(Momentum,Core,cfg)
    local world,pawn,enemy={},{},{}
    function enemy:GetWorld() return world end
    function enemy:GetAddress() return 1 end
    local context={alive=true,scope='world',pawn=pawn,world=world,now=2}
    local core=Core.new(cfg)
    core:reset('player',context.scope)
    local class='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
    local ability={GetClass=function()return class end,GetAvatarActorFromActorInfo=function()return pawn end,
        GetAddress=function()return 3 end,ActivationCount=1,bIsActive=true}
    local bullet=setmetatable({GetAddress=function()return 2 end}, {__index=function(_,name)
        assert(name~='BulletTags' and name~='BulletData','combat must use the scalar tag interface')
    end})
    local reads,checks=0,0
    local hooks={}
    local bulletTag
    local native={
        valid=function(object)return object~=nil end,path=function(object)return object end,object=function(object)return object end,
        ref=function(object)return object end,sameRef=function(first,second)return first==second end,
        text=function(name)return name end,softSword=function()return true end,
        context=function()return context end,log=function()end,
        unwrap=function(payload)reads=reads+1;return payload end,
        find=function(path)
            if path=='/Script/SGameCombatSystem.BulletInterface:HasMatchingTag' then
                return function(object,tag)assert(object==bullet);checks=checks+1;return tag.TagName==bulletTag end
            end
            return {GetFunctionFlags=function()return 0 end}
        end,
    }
    FName=function(name)return name end
    RegisterHook=function(path,callback)
        hooks[path:match('([^/]+)$')]=callback
    end
    local cues={}
    local adapter=Momentum.new(native,core,function(first,last)cues[#cues+1]=first..':'..last end)
    local ok,why=pcall(function()
        local foreign={GetAvatarActorFromActorInfo=function()return {} end}
        adapter:guard(foreign,nil);assert(reads==0)
        local outcome={TagName='Deflect.Result.Normal'}
        local hit={DefenderAvatar=pawn,SourceAvatar=enemy,SourceBullet=bullet,DeflectResult=outcome,HitGameTime=2}
        adapter:guard(ability,hit);assert(checks==0)
        outcome.TagName='Deflect.Result.Perfect'
        adapter:guard(ability,hit);assert(checks>0 and core.energy==cfg.gainPerfectGuard)
        adapter:guard(ability,hit);assert(core.energy==cfg.gainPerfectGuard)
        assert(#cues==0)
        adapter:install();assert(adapter.ready)
        local stanceImpact=hooks['BP_StanceAction_Base_Player.BP_StanceAction_Base_Player_C:On Impact']
        local nativeParry=setmetatable({GetClass=function()return 'Another parry' end},{__index=ability})
        hit.SourceAction={DeflectBulletType=2};hit.HitGameTime=3
        stanceImpact(ability,4,hit);adapter:guard(nativeParry,hit)
        assert(core.energy==cfg.gainPerfectGuard+cfg.gainPerfectBlue)
        hit.HitGameTime=3.1
        adapter:guard(nativeParry,hit)
        assert(core.energy==cfg.gainPerfectGuard+2*cfg.gainPerfectBlue)
        assert(#cues==1 and cues[1]=='1:1')

        local evade=hooks['BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:OnEvadeDamage']
        local execution=hooks['BP_Hun_PerfectDodge_ExecutionBase.BP_Hun_PerfectDodge_ExecutionBase_C:Do Perfect Dodge']
        local dodge=hooks['BP_PlayerPerfectDodge_Base.BP_PlayerPerfectDodge_Base_C:Do Perfect Dodge']
        bulletTag='Bullet.Tag.Feature.Deflect.RedEye'
        local before=core.energy
        local received={Bullet=bullet,HitGameTime=4,SourceAction={DeflectBulletType=3}}
        ability['Current Frame']={SourceBullet=bullet,SourceAvatar=enemy,HitGameTime=4.02,DeflectResult=outcome}
        execution(ability,5,received);dodge(ability,5,received);evade(ability,enemy,bullet,true)
        assert(core.energy==before+cfg.gainPerfectRed)
        context.now=4;ability.ActivationCount=2;evade(ability,enemy,bullet,true)
        context.now=4.01;ability['Current Frame'].HitGameTime=4.01
        dodge(ability,6,received)
        assert(core.energy==before+2*cfg.gainPerfectRed)
        assert(#cues==2 and cues[2]=='2:2')
        core.energy=200
        local offer={}
        assert(core:payPursuit(offer) and core.energy==100)
        assert(core:settlePursuitPayment(offer,false) and core.energy==200 and #cues==2)
        core.energy=280;hit.HitGameTime=5;hit.SourceAction=nil;bulletTag=nil
        adapter:guard(ability,hit)
        assert(core.energy==300 and #cues==3 and cues[3]=='3:3')
        -- B-mode presentation keeps this native callback and its true/false
        -- result. Merely starting or playing a dodge must not grant momentum.
        core.energy=0;context.now=6;ability.ActivationCount=3;bulletTag=nil
        evade(ability,enemy,bullet,false);assert(core.energy==0)
        evade(ability,enemy,bullet,true);assert(core.energy==cfg.gainPerfectDodge)
        evade(ability,enemy,bullet,true);assert(core.energy==cfg.gainPerfectDodge)
        hit.HitGameTime=6.2;outcome.TagName='Deflect.Result.Perfect'
        adapter:guard(ability,hit);assert(core.energy==cfg.gainPerfectDodge+cfg.gainPerfectGuard)
    end)
    return {{name='原生完美格挡及完美闪避增势能，蓝红事件去重与满格提示',passed=ok,error=why}},19
end
