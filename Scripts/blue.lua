local M={}
local WEAPONS='/Script/SGameCombatSystem.CharacterWeaponsComponent:'
local MAIN='Weapon.Slot.Main'
local PHASE='/MagCombatAbilities/Actions/GAAction_ActionPhase.GAAction_ActionPhase_C:Received_ActionBegin'
local ATTACK_DATA='/Script/SGameCombatSystem.BulletAttackModule:GetModifiedAttackData'
local BASE='/PBZCombatAsset/Prototypes/Abilities/Base/'
local ATTACK_BASES={
    'BP_LightAttack_Base','BP_HeavyAttack_Base','BP_LightAttack_Air_Base',
    'BP_HeavyAttack_Air_Base','BP_LightAttack_AirLand_Base','BP_CombatArt_Base',
}
local SWITCH_CLASSES={
    BASE..'BP_SwitchAttack_Base.BP_SwitchAttack_Base_C',
    BASE..'BP_SwitchAttack_SimpleAir_Base.BP_SwitchAttack_SimpleAir_Base_C',
    '/PBZCombatAsset/Prototypes/Abilities/BP_SwitchAttack_Default.BP_SwitchAttack_Default_C',
    '/PBZCombatAsset/ActorData/Players/Hun/Abilities/HeiMoShang/GA_Hun_HeiMoShang_SWT.GA_Hun_HeiMoShang_SWT_C',
}
local SWORD='/PBZCombatAsset/ActorData/Players/Hun/Weapon/SlitheringSword/Weapon_Hun_SlitheringSword.Weapon_Hun_SlitheringSword'
local DAMAGE_TAGS={'Damage.Attack.Target.PhysicalDamage','Damage.Attack.Target.ElementDamage','Damage.Attack.Target.AngerDamage'}

function M.new(N,window)
    local s={hooks={},callbacks={},attackBases={}}
    local mainTag
    local function configAt(component,index)
        if index~=0 and index~=1 then return end
        local data={}
        if component:GetSlotWeapon(mainTag,index,data)==true then
            return N.ref(N.object(data.WeaponConfig))
        end
    end
    local function own(c,binding)
        return c and c.alive and c.scope==binding.scope and binding.state.generation==binding.generation
    end
    local rememberSwitch
    local function finishSwitch(binding,now)
        local cast=binding.switchCast
        binding.switchCast=nil
        local state=binding.state
        state:advance(now)
        state.blueSwitchCasting=nil
        if state.mode=='blue_pending' then
            N.log(('BLUE switch attack ended activation=%d pending_seconds=%g'):format(cast.activation,state.pending))
        end
    end
    local function advance(c,candidate,readMontage)
        local binding=s.binding
        if not binding then return end
        local state=binding.state
        if not own(c,binding) or c.now<state.now then
            if state.generation==binding.generation then state:clearColor('blue player scope changed') end
            s.binding=nil
            return
        end
        if state.mode=='blue_pending' then
            if readMontage then
                local montage=c.asc.LocalAnimMontageInfo
                candidate=montage and N.object(montage.AnimatingAbility)
            end
            local cast=binding.switchCast
            if cast then
                local ability=N.resolve(cast.ability)
                if not ability or not ability.bIsActive or ability.ActivationCount~=cast.activation then
                    finishSwitch(binding,c.now)
                end
            elseif candidate and not binding.switchObserved then
                rememberSwitch(c,binding,candidate)
            end
        end
        state:advance(c.now)
        if state.mode=='blue_pending' or state.mode=='blue_active' then return binding,candidate end
        s.binding=nil
        N.log('BLUE ended reason='..tostring(state.reason))
    end
    local function cancel(reason)
        if not s.binding then return end
        s.binding.state:clearColor(reason)
        s.binding=nil
        N.log('BLUE ended reason='..reason)
    end
    local function switchBefore(context,slot,index)
        if not s.binding and not window.armed then return end
        if N.text(N.unwrap(slot).TagName)~=MAIN then return end
        local c=N.context()
        local component=N.object(context)
        if not c or not c.alive or not N.sameRef(N.ref(c.pawn),component:GetOwner()) then return end
        local old=component:GetCurrentWeaponIndex(mainTag,false)
        local asked=N.unwrap(index)
        local frame={parent=s.switch,component=N.ref(component),scope=c.scope,old=old,asked=asked}
        s.switch=frame
        if old==asked or s.binding then return end
        frame.oldConfig=configAt(component,old)
        frame.nextConfig=configAt(component,asked)
        if not frame.oldConfig or frame.oldConfig.path~=SWORD or not frame.nextConfig or frame.nextConfig.path==SWORD then return end
        frame.offer=window:offerBlueSwitch(c)
        if not frame.offer then return end
        frame.state=window.core
        frame.generation=frame.state.generation
        window.switchOffer=frame.offer
    end
    local function switchAfter(context,returned,slot,index)
        local frame=s.switch
        if not frame or N.text(N.unwrap(slot).TagName)~=MAIN or frame.asked~=N.unwrap(index) then return end
        local component=N.object(context)
        if not N.sameRef(frame.component,component) then return end
        s.switch=frame.parent
        if window.switchOffer==frame.offer then window.switchOffer=frame.parent and frame.parent.offer end
        local current=component:GetCurrentWeaponIndex(mainTag,false)
        if current==frame.old then return end
        if s.binding then
            if current~=s.binding.index then cancel('weapon changed') end
            return
        end
        if not frame.offer or N.unwrap(returned)~=true or current~=frame.asked
            or frame.state.generation~=frame.generation then return end
        local c=N.context()
        local config=configAt(component,current)
        if not c or c.scope~=frame.scope or not config or not N.sameRef(frame.nextConfig,N.resolve(config)) then return end
        if not window:commitBlueSwitch(c,frame.state,frame.offer,config.path) then return end
        s.binding={state=frame.state,generation=frame.generation,scope=c.scope,component=frame.component,
            index=current,config=config,originIndex=frame.old,originConfig=frame.oldConfig}
        N.log('BLUE switch confirmed weapon='..config.path..' energy='..frame.state.energy)
    end
    local function replaced(context,slot,index)
        local binding=s.binding
        if not binding or not N.sameRef(binding.component,N.object(context))
            or N.text(N.unwrap(slot).TagName)~=MAIN then return end
        local changed=N.unwrap(index)
        local expected=changed==binding.index and binding.config or changed==binding.originIndex and binding.originConfig
        if not expected then return end
        local actual=configAt(N.object(context),changed)
        if not N.sameRef(expected,N.resolve(actual)) then cancel('main equipment changed') end
    end
    local function attackKind(c,binding,ability)
        if not N.valid(ability) or type(ability.ActivationCount)~='number'
            or not N.sameRef(N.ref(c.pawn),ability:GetAvatarActorFromActorInfo()) then return end
        local class=ability:GetClass()
        local path=N.path(class)
        if not path or not path:match('^/PBZCombatAsset/ActorData/Players/Hun/Abilities/') then return end
        local switch=(s.groundSwitch and ability:IsA(s.groundSwitch))
            or (s.airSwitch and ability:IsA(s.airSwitch))
            or (s.defaultSwitch and ability:IsA(s.defaultSwitch))
            or path:match('%.GA_Hun_[^%.]+_SWT[%w_]*_C$')~=nil
        if not switch and not path:match('/Abilities/[^/]+/Attack/') then
            local attack=false
            for _,base in ipairs(s.attackBases) do
                if ability:IsA(base) then attack=true;break end
            end
            if not attack then return end
        end
        local config=N.object(ability:GetCurrentSourceObject())
        if not N.sameRef(binding.config,config) then
            if not switch and N.valid(config) then return end
            local component=N.resolve(binding.component)
            if not component then return end
            local outTag,outConfig,outIndex={},{},{}
            if switch then
                component:GetChangeWeaponAbilityWeapon(ability,outTag,outConfig,outIndex)
            else
                component:GetAbilityWeapon(ability,outTag,{},outConfig,outIndex)
            end
            local slot=outTag.OutSlotTag
            if not slot or N.text(slot.TagName)~=MAIN or outIndex.Index~=binding.index
                or not N.sameRef(binding.config,N.object(outConfig.WeaponConfig)) then return end
        end
        return switch and 'switch' or 'attack'
    end
    rememberSwitch=function(c,binding,ability)
        if not N.valid(ability) or not ability.bIsActive or attackKind(c,binding,ability)~='switch' then return end
        local ref=N.ref(ability)
        if not ref then return end
        binding.switchObserved=true
        binding.switchCast={ability=ref,activation=ability.ActivationCount}
        binding.state.blueSwitchCasting=true
        binding.state.pending=binding.state.cfg.bluePendingSeconds
        N.log('BLUE switch attack started activation='..ability.ActivationCount..' move='..N.path(ability:GetClass()))
    end
    local function switchAttackStarted(context)
        local binding=s.binding
        if not binding or binding.state.mode~='blue_pending' or binding.switchObserved then return end
        advance(N.context(),N.object(context))
    end
    local function switchAttackEnded(context)
        local binding=s.binding
        local cast=binding and binding.switchCast
        if not cast then return end
        local ability=N.object(context)
        if not N.sameRef(cast.ability,ability) or ability.ActivationCount~=cast.activation then return end
        local c=N.context()
        if own(c,binding) and c.now>=binding.state.now then finishSwitch(binding,c.now) end
    end
    local function observe(c,binding,ability,expectedTimeline)
        if binding.state.mode~='blue_pending' or not N.valid(ability) or not ability.bIsActive
            or attackKind(c,binding,ability)~='attack' then return end
        local task=ability:GetPlayTimelineTask()
        if not N.valid(task) then return end
        local timeline=N.object(task.Timeline)
        if not N.valid(timeline) or expectedTimeline and not N.sameRef(N.ref(timeline),expectedTimeline) then return end
        local name=N.text(timeline:GetFName())
        if name=='Failed' or name:match('^Failed_%d+$') then return end
        if binding.state:attack(binding.config.path,false,true) then
            binding.switchCast=nil
            N.log('BLUE first attack activation='..ability.ActivationCount..' move='..N.path(ability:GetClass())..
                ' drain_seconds='..binding.state.cfg.blueDrainSeconds)
        end
    end
    local function phase(context)
        if not s.binding or s.binding.state.mode~='blue_pending' then return end
        local c=N.context()
        local action=N.object(context)
        if not N.valid(action) then return end
        local ability=action:GetAbility()
        local binding=advance(c,ability)
        if binding then observe(c,binding,ability,action:GetTimeline()) end
    end
    local function damage(context,output)
        local binding=s.binding
        if not binding then return end
        local module=N.object(context)
        local bullet=N.object(module.Bullet)
        if not N.valid(bullet) then return end
        local c=N.context()
        if not own(c,binding) or not N.sameRef(N.ref(c.pawn),N.object(bullet.BulletOwnerAvatar)) then return end
        local ability=N.object(bullet.BulletSourceAbility)
        binding=advance(c,ability)
        if not binding then return end
        local kind=attackKind(c,binding,ability)
        if not kind then return end
        -- A hit may reach native calculation in the same frame as the first action.
        if kind=='attack' then observe(c,binding,ability) end
        local hp,shachi=binding.state:blueMultipliers(binding.config.path,kind=='switch')
        if not hp then return end
        local data=N.unwrap(output)
        local changes={}
        for i,tag in ipairs(DAMAGE_TAGS) do
            local key={TagName=FName(tag)}
            if data:Contains(key) then
                local value=data:Find(key)
                local stock=value:get()
                if type(stock)=='number' then
                    changes[#changes+1]={value=value,amount=stock*(i==3 and shachi or hp)}
                end
            end
        end
        for _,change in ipairs(changes) do change.value:set(change.amount) end
        binding.loggedDamage=binding.loggedDamage or {}
        if #changes>0 and not binding.loggedDamage[kind] then
            binding.loggedDamage[kind]=true
            N.log(('BLUE attack data scaled channels=%d hp=x%g shachi=x%g move=%s'):format(
                #changes,hp,shachi,N.path(ability:GetClass())))
        end
    end
    function s:update(c)
        local binding,ability=advance(c,nil,true)
        if not binding or binding.state.mode~='blue_pending' then return end
        if ability then observe(c,binding,ability) end
    end
    function s:activeState()
        return self.binding and self.binding.state
    end
    function s:install()
        local function hook(path,native,pre,post)
            if self.hooks[path] then return true end
            local fn=N.find(path)
            if not fn then return false end
            assert(((fn:GetFunctionFlags()&0x400)~=0)==native,'blue hook ABI changed: '..path)
            local function safe(callback)
                return function(...)
                    if not callback then return end
                    local ok,why=pcall(callback,...)
                    if not ok and self.errors[path]~=tostring(why) then
                        self.errors[path]=tostring(why)
                        N.log('BLUE hook failed '..path..' '..tostring(why))
                    end
                end
            end
            local before,after=safe(pre),safe(post)
            self.callbacks[#self.callbacks+1]=before
            if native then
                self.callbacks[#self.callbacks+1]=after
                RegisterHook(path,before,after)
            else RegisterHook(path,before) end
            self.hooks[path]=true
            return true
        end
        self.errors=self.errors or {}
        mainTag=mainTag or {TagName=FName(MAIN)}
        self.groundSwitch=self.groundSwitch or N.find(SWITCH_CLASSES[1])
        self.airSwitch=self.airSwitch or N.find(SWITCH_CLASSES[2])
        self.defaultSwitch=self.defaultSwitch or N.find(SWITCH_CLASSES[3])
        self.attackBases={}
        for _,name in ipairs(ATTACK_BASES) do
            local class=N.find(BASE..name..'.'..name..'_C')
            if class then self.attackBases[#self.attackBases+1]=class end
        end
        local switching=hook(WEAPONS..'SetCurrentWeapon',true,switchBefore,switchAfter)
        local replacement=hook(WEAPONS..'SetSlotWeapon',true,nil,replaced)
        hook(WEAPONS..'OnRestarted',true,nil,function(context)
            if self.binding and N.sameRef(self.binding.component,N.object(context)) then cancel('player restarted') end
        end)
        local phaseReady=hook(PHASE,false,phase)
        local damageReady=hook(ATTACK_DATA,true,nil,damage)
        for _,class in ipairs(SWITCH_CLASSES) do
            hook(class..':K2_ActivateAbility',false,switchAttackStarted)
            hook(class..':K2_OnEndAbility',false,switchAttackEnded)
        end
        window.blueReady=switching and replacement and phaseReady and damageReady
        if window.blueReady and not self.ready then
            self.ready=true
            N.log('BLUE switch, attack phase and attack data hooks ready')
        end
    end
    return s
end

return M
