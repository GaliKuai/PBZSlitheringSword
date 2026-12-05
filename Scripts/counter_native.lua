-- Exact borrowed-force callbacks, not the shared Defender.Perfect event alone.
local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/'
local BASE='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Base/BP_Hun_SlitheringSword_DeflectHeavyBase.BP_Hun_SlitheringSword_DeflectHeavyBase_C'
local CLASSES={}
for i=1,5 do local name='GA_Hun_SlitheringSword_DB'..i;CLASSES[ROOT..name..'.'..name..'_C']=true end
local IMPACT='/PBZDeflectSystem/BPL_DeflectUtils.BPL_DeflectUtils_C:Play Impact'
local FRAME='/PBZDeflectSystem/Actions/GAA_DeflectFrame.GAA_DeflectFrame_C'
local PREPARE='GameplayEvent.Ability.Action.SlitheringSword.DeflectAttack.Prepare'
local PERFECT='Deflect.Result.Perfect'
local STRONG='Deflect.Result.PerfectCounter'
local END=BASE..':K2_OnEndAbility'
local BULLET_ROOT='/PBZCombatAsset/ActorData/Players/Hun/BulletData/SlitheringSword/Attack/'
local DAMAGE_TAGS={'Damage.Attack.Target.PhysicalDamage','Damage.Attack.Target.ElementDamage'}
function M.new(N,window,onGuard,onBulletInitialized)
    local s={hooks={},callbacks={}}
    local function same(a,b)return N.valid(a)and N.valid(b)and a:GetAddress()==b:GetAddress()and N.path(a)==N.path(b)end
    function N.softSword(c)
        local f=N.find('/Script/GameplayTags.GameplayTagAssetInterface:HasMatchingGameplayTag')
        return f and f(c.pawn,{TagName=FName('Weapon.Type.SlitheringSword')})==true or false
    end
    local function own(a,c)
        return N.valid(a)and CLASSES[N.path(a:GetClass())]==true and same(a:GetAvatarActorFromActorInfo(),c.pawn)
    end
    function N.restoreCounterFrame(castId)
        local frame=s.frame
        if not frame or frame.castId~=castId then return end
        local action=N.resolve(frame.action)
        if action and N.text(action['Melee Result'].TagName)==STRONG then
            action['Melee Result']={TagName=FName(PERFECT)}
            assert(N.text(action['Melee Result'].TagName)==PERFECT,'counter frame restore failed')
        end
        s.frame=nil
    end
    local function counterFrame(context,ending)
        local action=N.object(context)
        if ending then
            if s.frame and N.sameRef(s.frame.action,action) then N.restoreCounterFrame(s.frame.castId)end
            return
        end
        local cast=window.cast
        local counter=window.core and window.core.counter
        if not cast or not counter or counter.tier<1 or not N.valid(action) then return end
        local ability=N.object(action:GetAbility())
        if not N.sameRef(cast.ref,ability) or ability.ActivationCount~=cast.count then return end
        local c=N.context()
        if not c or not c.alive or c.scope~=window.scope or not own(ability,c) then return end
        local timeline=action:GetOuter()
        if not N.valid(timeline) or not same(timeline:GetOuter(),ability) then return end
        if N.text(action['Prepare Event'].TagName)~=PREPARE
            or N.text(action['Melee Result'].TagName)~=PERFECT then return end
        if s.frame then N.restoreCounterFrame(s.frame.castId)end
        s.frame={action=N.ref(action),castId=cast.id}
        action['Melee Result']={TagName=FName(STRONG)}
        assert(N.text(action['Melee Result'].TagName)==STRONG,'counter result write failed')
        N.log('COUNTER armed native PerfectCounter activation='..cast.count)
    end

    local function scaleCounterBullet(context,newLifetime)
        local cast=window.cast
        if not cast or not cast.damageMultiplier or cast.damageMultiplier==1 then return end
        local ok,why=pcall(function()
            local module=N.object(context)
            if not N.valid(module) or N.path(module:GetClass())~='/Script/PBZCombatAsset.PBZ_BulletAttackModule' then return end
            local bullet=N.object(module.Bullet)
            if not N.valid(bullet) then return end
            local ability=N.object(bullet.BulletSourceAbility)
            if not N.sameRef(cast.ref,ability) or ability.ActivationCount~=cast.count then return end
            local c=N.context()
            if not c or not c.alive or c.scope~=window.scope
                or not same(N.object(bullet.BulletOwnerAvatar),c.pawn) or not own(ability,c) then return end
            local variant=N.path(ability:GetClass()):match('SlitheringSword_(DB[1-5])_C$')
            local data=N.object(module.BulletData)
            local path=N.path(data)
            local name=variant and path and path:match('/(B_Hun_SlitheringSword_'..variant..'_%d+)%.')
            if not name or path~=BULLET_ROOT..name..'.'..name then return end
            cast.scaledBullets=cast.scaledBullets or {}
            local key=module:GetAddress()
            local life=cast.scaledBullets[key]
            if not newLifetime and life and N.sameRef(life,bullet) then return end
            cast.scaledBullets[key]=N.ref(bullet)
            for _,channel in ipairs(DAMAGE_TAGS) do
                module:AddModifier({TagName=FName(channel)},1,cast.damageMultiplier)
            end
            N.log(string.format('COUNTER damage applied: %s; physical and elemental x%g; activation=%d',
                name,cast.damageMultiplier,cast.count))
        end)
        if not ok and not cast.damageError then
            cast.damageError=true
            N.log('COUNTER damage modifier failed: '..tostring(why))
        end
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
                if result~=PERFECT and result~=STRONG then return end
                local defender=N.object(f.DefenderAvatar);local target=N.object(f.SourceAvatar);local bullet=N.object(f.SourceBullet)
                if not same(defender,c.pawn)or not N.valid(target)or same(target,c.pawn)or not same(target:GetWorld(),c.world)or not N.valid(bullet)then return end
                window:perfect(c,a,a.ActivationCount,target,bullet)
            end
        end)
        if not ok then N.log('COUNTER callback failure: '..tostring(err));window:clear('callback failure')end
    end
    local function frameEvent(context,ending)
        local ok,why=pcall(counterFrame,context,ending)
        if not ok then N.log('COUNTER frame update failed: '..tostring(why))end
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
    local function impact(_,ability,handle,data)
        if onGuard then
            local ok,why=pcall(function()
                local source=N.object(ability)
                if N.valid(source) and not CLASSES[N.path(source:GetClass())] then onGuard(source,data) end
            end)
            if not ok and s.guardError~=tostring(why) then
                s.guardError=tostring(why)
                N.log('MOMENTUM guard event failed: '..s.guardError)
            end
        end
        capture('perfect',ability,data)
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
        local impactReady=install(IMPACT,impact,false)
        local ended=install(END,function(context,cancelled)capture('end',context,nil,cancelled)end,false)
        local frameEnd=install(FRAME..':Received_ActionEnd',function(context)frameEvent(context,true)end,false)
        if frameEnd then install(FRAME..':Received_ActionBegin',function(context)frameEvent(context,false)end,false)end
        -- Nonempty Blueprint event bodies verified in the offline capture.
        -- Read-only diagnostics: do not equate an arbitrary event with success.
        install(BASE..':EventReceived_25CB3F1A437D802844DC89B1E1C792DA',observeEvent,false)
        install(BASE..':EventReceived_12F1E8BF48B75178D37251812C563920',observeEvent,false)
        install('/Script/SGameCombatSystem.BulletModuleBase:OnBulletInitialized',
            function(context)
                scaleCounterBullet(context,true)
                if onBulletInitialized then onBulletInitialized(context) end
            end,true)
        for _,name in ipairs({'GetModifiedAttackData','DealDamageToAvatar','DealDamageCustom','TryAttack'}) do
            install('/Script/SGameCombatSystem.BulletAttackModule:'..name,
                function(context)scaleCounterBullet(context,false)end,true,true)
        end
        return timeline and activate and impactReady and ended
    end
    return s
end
return M
