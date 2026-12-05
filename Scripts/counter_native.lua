-- Exact borrowed-force callbacks, not the shared Defender.Perfect event alone.
local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/'
local BASE='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Base/BP_Hun_SlitheringSword_DeflectHeavyBase.BP_Hun_SlitheringSword_DeflectHeavyBase_C'
local CLASSES={}
for i=1,5 do local name='GA_Hun_SlitheringSword_DB'..i;CLASSES[ROOT..name..'.'..name..'_C']=true end
local IMPACT='/PBZDeflectSystem/BPL_DeflectUtils.BPL_DeflectUtils_C:Play Impact'
local END=BASE..':K2_OnEndAbility'
function M.new(N,window)
    local s={hooks={},callbacks={}}
    local function same(a,b)return N.valid(a)and N.valid(b)and a:GetAddress()==b:GetAddress()and N.path(a)==N.path(b)end
    function N.softSword(c)
        local f=N.find('/Script/GameplayTags.GameplayTagAssetInterface:HasMatchingGameplayTag')
        return f and f(c.pawn,{TagName=FName('Weapon.Type.SlitheringSword')})==true or false
    end
    local function own(a,c)
        return N.valid(a)and CLASSES[N.path(a:GetClass())]==true and same(a:GetAvatarActorFromActorInfo(),c.pawn)
    end
    function N.interruptCounter(c,cast,target)
        local ability=N.resolve(cast.ref)
        if not own(ability,c) or ability.ActivationCount~=cast.count then return false end
        local ready,reason=N.canInterruptForPursuit(c,target,cast.edge)
        if not ready then return false,reason end
        return N.forceCancelAction(c,ability)
    end
    local function capture(kind,ability,data,cancelled)
        if not window.armed then return end
        local ok,err=pcall(function()
            local a=N.object(ability);local c=N.context()
            if not c or not own(a,c)then return end
            if kind=='begin'then
                N.log('COUNTER begin class='..N.path(a:GetClass())..' activation='..tostring(a.ActivationCount))
                window:begin(c,a,a.ActivationCount)
            elseif kind=='end'then
                N.log('COUNTER end activation='..tostring(a.ActivationCount)..' cancelled='..tostring(N.unwrap(cancelled)))
                window:ended(c,a,a.ActivationCount,N.unwrap(cancelled)==true)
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
    local function observeEvent(context,payload)
        if not window.armed then return end
        local ok,err=pcall(function()
            local a=N.object(context);local c=N.context()
            if not c or not own(a,c)then return end
            local data=N.unwrap(payload)
            N.log('COUNTER native event tag='..N.text(data.EventTag.TagName)..' activation='..tostring(a.ActivationCount)
                ..' instigator='..tostring(N.path(N.object(data.Instigator)))..' target='..tostring(N.path(N.object(data.Target)))
                ..' optional='..tostring(N.path(N.object(data.OptionalObject))))
        end)
        if not ok then N.log('COUNTER event diagnostic failed: '..tostring(err))end
    end
    function s:install()
        local timeline=install('/Script/LegoAbility.LegoAbility:PlayTimeline',function(context)capture('begin',context)end,true,true)
        local activate=install(BASE..':K2_ActivateAbility',function(context)capture('begin',context)end,false)
        -- Exact known variants, not runtime ability enumeration. Blueprint
        -- subclasses may override activation; each available one is retained.
        for i=1,5 do
            local name='GA_Hun_SlitheringSword_DB'..i
            install(ROOT..name..'.'..name..'_C:K2_ActivateAbility',function(context)capture('begin',context)end,false)
        end
        local impact=install(IMPACT,function(_,ability,handle,data)capture('perfect',ability,data)end,false)
        local ended=install(END,function(context,cancelled)capture('end',context,nil,cancelled)end,false)
        -- Nonempty Blueprint event bodies verified in the offline capture.
        -- Read-only diagnostics: do not equate an arbitrary event with success.
        install(BASE..':EventReceived_25CB3F1A437D802844DC89B1E1C792DA',observeEvent,false)
        install(BASE..':EventReceived_12F1E8BF48B75178D37251812C563920',observeEvent,false)
        return timeline and activate and impact and ended
    end
    return s
end
return M
