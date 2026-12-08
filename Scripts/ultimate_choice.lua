-- LT gives the existing purple red/blue choice. Exact ability/timeline events
-- and direct known getters only; no object, ability, slot or timeline scans.
local M={}
local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/GA_Hun_SlitheringSword_C.GA_Hun_SlitheringSword_C_C'
local SWITCH='/SGameCombatSystem/Weapon/Input/IA_ChangeWeapon.IA_ChangeWeapon'
local SWORD='/PBZCombatAsset/ActorData/Players/Hun/Weapon/SlitheringSword/Weapon_Hun_SlitheringSword.Weapon_Hun_SlitheringSword'
local CHANGE='/PBZCombatAsset/Prototypes/BPL_PBZCombatUtils.BPL_PBZCombatUtils_C:Change Weapon'
local CHANGE_OWNER='/PBZCombatAsset/Prototypes/BPL_PBZCombatUtils.Default__BPL_PBZCombatUtils_C'
M.class=CLASS
function M.new(N,core,window,playCue)
    local s={traceCount=0}
    local function trace(r,message)
        if not r or not r.trace or (r.traceEvents or 0)>=12 then return end
        r.traceEvents=(r.traceEvents or 0)+1
        N.log('LT BLUE TRACE activation='..r.activation..' '..message)
    end
    local function owns(c,r)
        return c and c.alive and c.scope==r.scope and core.generation==r.generation and c.now>=r.at
    end
    local function owner(c,a)
        return N.valid(a)and N.sameRef(N.ref(c.pawn),a:GetAvatarActorFromActorInfo())
    end
    local function drop(reason)
        local r=s.active;s.active=nil
        if r and core.window==r.offer then core.window=nil;core.reason=reason end
    end
    local function input(c)
        local action=N.find(SWITCH);if not N.valid(action)then return end
        local lib=N.find('/Script/SGameInputSystem.Default__SGameInputUtils')
        if not N.valid(lib)then return end
        local component=lib:GetSGameInputComponent(c.pawn)
        if not N.valid(component)then return end
        return component:IsHolding(action)==true
    end
    function s:begin(c,a,timeline)
        if not c or not c.alive or c.scope~=core.scope or c.now<core.now or not N.softSword(c)
            or not owner(c,a)or not a.bIsActive or N.path(a:GetClass())~=CLASS then return end
        if not N.valid(timeline)then return end
        local name=timeline:GetFName():ToString()
        if name~='Main'and name~='Perfect'then return end
        local activation=a.ActivationCount
        if type(activation)~='number'then return end
        if self.seen and self.seen.scope==c.scope and self.seen.generation==core.generation
            and self.seen.activation==activation and N.sameRef(self.seen.ability,a)then return end
        self.seen={scope=c.scope,generation=core.generation,ability=N.ref(a),activation=activation}
        window:clear('LT choice begins',c)
        core:advance(c.now);core:clearColor('LT purple choice');core.energy=300
        window:enableLive(c)
        local untilTime=c.now+(core.cfg.ultimateChoiceSeconds or 1)
        local offer={tier=3,showAt=c.now,untilTime=untilTime,ultimateChoice=true,ultimateHeld=true,pursuitUnavailable=true,
            redChoice={showAt=c.now,untilTime=untilTime},blueChoice={untilTime=untilTime,ultimateChoice=true}}
        core.window=offer
        self.active={scope=c.scope,generation=core.generation,at=c.now,ability=N.ref(a),activation=activation,offer=offer,
            switchDown=input(c),trace=self.traceCount<6}
        self.traceCount=self.traceCount+1
        trace(self.active,'begin purple energy='..core.energy)
        if playCue then playCue(1,3)end
    end
    function s:ended(c,a)
        local r=self.active
        if not r or r.endedAt or not owns(c,r)or not N.sameRef(r.ability,a)or a.ActivationCount~=r.activation then return end
        core:advance(c.now)
        r.endedAt=c.now;r.offer.ultimateHeld=false
        local untilTime=c.now+(core.cfg.ultimateChoiceSeconds or 1)
        r.offer.untilTime=untilTime;r.offer.redChoice.untilTime=untilTime;r.offer.blueChoice.untilTime=untilTime
        trace(r,'native end mode='..core.mode..' energy='..core.energy)
    end
    function s:interrupt(c,offer)
        local r=self.active
        if not r or (offer~=r.offer and offer~=r.offer.redChoice and offer~=r.offer.blueChoice)then return true end
        if not owns(c,r)or core.window~=r.offer or core.mode~='purple'or not N.softSword(c)then return false end
        if r.endedAt then return c.now<r.offer.untilTime end
        local a=N.resolve(r.ability)
        if not owner(c,a)or a.ActivationCount~=r.activation then return false end
        if a.bIsActive then
            trace(r,'cancel requested')
            local accepted=N.forceCancelAction(c,a)
            if not accepted or N.valid(a)and a.bIsActive and a.ActivationCount==r.activation then
                trace(r,'cancel refused');return false
            end
        end
        self:ended(c,a)
        return owns(c,r)and core.window==r.offer and core.mode=='purple'
    end
    local function switch(c,r)
        local cls=N.find('/Script/SGameCombatSystem.CharacterWeaponsComponent')
        if not N.valid(cls)then return end
        local component=c.pawn:GetComponentByClass(cls)
        if not N.valid(component)then return end
        local tag={TagName=FName('Weapon.Slot.Main')}
        if component:GetCurrentChangeWeaponCooldown(tag)>0 then return end
        local current=component:GetCurrentWeaponIndex(tag,false)
        local nextIndex=component:GetNextWeaponIndex(tag)
        local count=component:GetSlotWeapons(tag)
        if (count~=2 and count~=3)or nextIndex==current or nextIndex<0 or nextIndex>=count then return end
        local nextData={}
        if not component:GetSlotWeapon(tag,nextIndex,nextData)then return end
        local config=N.object(nextData.WeaponConfig)
        if not N.valid(config)or N.path(config)==SWORD then return end
        -- Native Change Weapon pairs SetCurrentWeapon with SetArmed and
        -- StartChangeWeaponCooldown. A bare index write leaves this press's
        -- buffered native switch eligible to run again and cancel blue.
        local change=N.find(CHANGE)
        if not change then N.log('LT switch failed: native Change Weapon unavailable');return end
        local changeOwner=N.find(CHANGE_OWNER)
        if not N.valid(changeOwner)then N.log('LT switch failed: Change Weapon default object unavailable');return end
        trace(r,'switch requested '..current..'->'..nextIndex)
        if not s:interrupt(c,r.offer)then return end
        if component:GetCurrentWeaponIndex(tag,false)~=current then
            trace(r,'native switch already changed during cancellation');return
        end
        -- UE4SS's callable UFunction consumes Context before the five reflected
        -- parameters, including for static Blueprint library functions.
        local ok,why=pcall(change,changeOwner,c.pawn,tag,nextIndex,true,c.pawn)
        if not ok then
            N.log('LT switch failed: native Change Weapon call: '..tostring(why))
            return -- Preserve the ended LT choice for native/buffered switching.
        end
        local actual=component:GetCurrentWeaponIndex(tag,false)
        local cooldown=component:GetCurrentChangeWeaponCooldown(tag)
        trace(r,'switch returned current='..actual..' cooldown='..cooldown..' mode='..core.mode..' energy='..core.energy)
        if actual~=nextIndex then N.log('LT switch failed: native Change Weapon did not select requested index')end
    end
    function s:update(c)
        local r=self.active;if not r then return end
        if not owns(c,r)or not N.softSword(c)then drop('LT choice lifecycle ended');return end
        if core.window~=r.offer or core.mode~='purple'then self.active=nil;return end
        if not r.endedAt then
            local a=N.resolve(r.ability)
            if not N.valid(a)or a.ActivationCount~=r.activation then drop('LT ability expired');return end
            if not a.bIsActive then self:ended(c,a)
            elseif not owner(c,a)then drop('LT owner expired');return
            elseif c.now-r.at>60 then drop('LT choice safety timeout');return end
        end
        core:advance(c.now)
        if core.window~=r.offer then self.active=nil;return end
        if r.endedAt then return end
        local game=N.find('/Script/Engine.Default__GameplayStatics')
        if N.valid(game)and game:IsGamePaused(c.pawn)then return end
        local down=input(c)
        if down and r.switchDown==false then r.switchDown=true;switch(c,r)
        elseif down~=nil then r.switchDown=down end
    end
    return s
end
return M
