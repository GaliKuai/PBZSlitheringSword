-- Exact borrowed-force callbacks, not the shared Defender.Perfect event alone.
local M={}
local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/GA_Hun_SlitheringSword_C.GA_Hun_SlitheringSword_C_C'
local IMPACT='/PBZDeflectSystem/BPL_DeflectUtils.BPL_DeflectUtils_C:Play Impact'
local END='/PBZCombatAsset/Prototypes/Abilities/Base/BP_CombatArt_Base.BP_CombatArt_Base_C:K2_OnEndAbility'
function M.new(N,window)
    local s={hooks={},callbacks={}}
    local function same(a,b)return N.valid(a)and N.valid(b)and a:GetAddress()==b:GetAddress()and N.path(a)==N.path(b)end
    function N.softSword(c)
        local f=N.find('/Script/GameplayTags.GameplayTagAssetInterface:HasMatchingGameplayTag')
        return f and f(c.pawn,{TagName=FName('Weapon.Type.SlitheringSword')})==true or false
    end
    local function own(a,c)
        return N.valid(a)and N.path(a:GetClass())==CLASS and same(a:GetAvatarActorFromActorInfo(),c.pawn)
    end
    local function capture(kind,ability,data,cancelled)
        if not window.armed then return end
        local ok,err=pcall(function()
            local a=N.object(ability);local c=N.context()
            if not c or not own(a,c)then return end
            if kind=='begin'then window:begin(c,a,a.ActivationCount)
            elseif kind=='end'then window:ended(c,a,a.ActivationCount,N.unwrap(cancelled)==true)
            else
                local f=N.unwrap(data);local result=N.text(f.DeflectResult.TagName)
                N.log('COUNTER impact result='..result..' activation='..tostring(a.ActivationCount))
                if result~='Deflect.Result.Perfect'and result~='Deflect.Result.PerfectCounter'then return end
                local defender=N.object(f.DefenderAvatar);local target=N.object(f.SourceAvatar);local bullet=N.object(f.SourceBullet)
                if not same(defender,c.pawn)or not N.valid(target)or same(target,c.pawn)or not same(target:GetWorld(),c.world)or not N.valid(bullet)then return end
                window:perfect(c,a,a.ActivationCount,target,bullet)
            end
        end)
        if not ok then N.log('COUNTER callback failure: '..tostring(err));window:clear('callback failure')end
    end
    local function install(path,callback,expectedNative,pre)
        if s.hooks[path]then return true end
        local f=N.find(path);if not f then return false end
        local native=(f:GetFunctionFlags()&0x400)~=0
        assert(native==expectedNative,'counter hook ABI changed: '..path)
        if native then
            local noop=function()end
            s.callbacks[#s.callbacks+1]=noop;s.callbacks[#s.callbacks+1]=callback
            if pre then RegisterHook(path,callback,noop)else RegisterHook(path,noop,callback)end
        else s.callbacks[#s.callbacks+1]=callback;RegisterHook(path,callback)end
        s.hooks[path]=true;return true
    end
    function s:install()
        local timeline=install('/Script/LegoAbility.LegoAbility:PlayTimeline',function(context)capture('begin',context)end,true,true)
        local activate=install(CLASS..':K2_ActivateAbility',function(context)capture('begin',context)end,false)
        local impact=install(IMPACT,function(_,ability,handle,data)capture('perfect',ability,data)end,false)
        local ended=install(END,function(context,cancelled)capture('end',context,nil,cancelled)end,false)
        return timeline and activate and impact and ended
    end
    return s
end
return M
