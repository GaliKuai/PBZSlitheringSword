return function(Momentum,Core,cfg)
    local world,pawn,enemy={},{},{}
    function enemy:GetWorld() return world end
    function enemy:GetAddress() return 1 end
    local context={alive=true,scope='world',pawn=pawn,world=world}
    local core=Core.new(cfg)
    core:reset('player',context.scope)
    local class='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
    local ability={GetClass=function()return class end,GetAvatarActorFromActorInfo=function()return pawn end}
    local bullet=setmetatable({GetAddress=function()return 2 end}, {__index=function(_,name)
        assert(name~='BulletTags' and name~='BulletData','combat must use the scalar tag interface')
    end})
    local reads,checks=0,0
    local native={
        valid=function(object)return object~=nil end,path=function(object)return object end,object=function(object)return object end,
        ref=function(object)return object end,sameRef=function(first,second)return first==second end,
        text=function(name)return name end,softSword=function()return true end,
        context=function()return context end,log=function()end,
        unwrap=function(payload)reads=reads+1;return payload end,
        find=function(path)
            assert(path=='/Script/SGameCombatSystem.BulletInterface:HasMatchingTag')
            return function(object)assert(object==bullet);checks=checks+1;return false end
        end,
    }
    FName=function(name)return name end
    local adapter=Momentum.new(native,core)
    local ok,why=pcall(function()
        local foreign={GetClass=function()return 'Another parry' end}
        adapter:guard(foreign,nil);assert(reads==0)
        local outcome={TagName='Deflect.Result.Normal'}
        local hit={DefenderAvatar=pawn,SourceAvatar=enemy,SourceBullet=bullet,DeflectResult=outcome,HitGameTime=2}
        adapter:guard(ability,hit);assert(checks==0)
        outcome.TagName='Deflect.Result.Perfect'
        adapter:guard(ability,hit);assert(checks>0 and core.energy==cfg.gainPerfectGuard)
        adapter:guard(ability,hit);assert(core.energy==cfg.gainPerfectGuard)
    end)
    return {{name='只在本地精防分支读取结果并通过标量原生接口检查标签',passed=ok,error=why}},4
end
