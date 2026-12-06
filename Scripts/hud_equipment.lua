-- Check the exact origin slot of a verified blue switch when available.
local M={}
local SWORD='/PBZCombatAsset/ActorData/Players/Hun/Weapon/SlitheringSword/Weapon_Hun_SlitheringSword.Weapon_Hun_SlitheringSword'
function M.capture(N,c,state)
    if not N.softSword(c) then return end
    local cls=N.find('/Script/SGameCombatSystem.CharacterWeaponsComponent')
    local component=cls and c.pawn:GetComponentByClass(cls)
    if not N.valid(component) then return end
    local slot={TagName=FName('Weapon.Slot.Main')}
    local index=component:GetCurrentWeaponIndex(slot,false)
    if type(index)~='number' or index<0 or index>=component:GetSlotWeapons(slot) then return end
    local out={}
    if component:GetSlotWeapon(slot,index,out)~=true then return end
    local config=N.object(out.WeaponConfig)
    if N.path(config)~=SWORD then return end
    state.swordEquipment={scope=c.scope,generation=state.generation,component=N.ref(component),index=index,config=N.ref(config)}
end
function M.read(N,c,state,blueBinding)
    if not c or not c.alive then return false,'player unavailable'end
    local cls=N.find('/Script/SGameCombatSystem.CharacterWeaponsComponent')
    if not N.valid(cls)then return false,'weapon component class unavailable'end
    local weapons=c.pawn:GetComponentByClass(cls)
    if not N.valid(weapons)then return false,'weapon component unavailable'end
    local slot={TagName=FName('Weapon.Slot.Main')}
    local count=weapons:GetSlotWeapons(slot)
    if count==0 then return false,'no main weapon'end
    local mode=state and state.mode
    local origin=mode=='gold' and state.swordEquipment
    if origin and origin.scope==c.scope and origin.generation==state.generation
        and N.sameRef(origin.component,weapons) then
        local data={}
        if origin.index<0 or origin.index>=count then return false,'gold origin slot unavailable' end
        return weapons:GetSlotWeapon(slot,origin.index,data)==true
            and N.sameRef(origin.config,N.object(data.WeaponConfig)), 'gold origin slot'
    end
    if state and state.energy>0 and (mode=='blue_pending' or mode=='blue_active') and blueBinding
        and blueBinding.state==state and blueBinding.generation==state.generation and blueBinding.scope==c.scope
        and N.sameRef(blueBinding.component,weapons) then
        local position=blueBinding.originIndex
        local data={}
        if weapons:GetSlotWeapon(slot,position,data)==true
            and N.sameRef(blueBinding.originConfig,N.object(data.WeaponConfig)) then
            return true,'cross-weapon '..mode
        end
        return false,'blue origin slot changed'
    end
    if count~=1 and count~=2 then
        if N.softSword(c) then return true,'soft sword current' end
        return false,'main slots unresolved ('..tostring(count)..')'
    end
    local function swordAt(index)
        local data={}
        if not weapons:GetSlotWeapon(slot,index,data)then return false end
        return N.path(N.object(data.WeaponConfig))==SWORD
    end
    local first=swordAt(0)
    local second=count==2 and swordAt(1)or false
    if not first and not second then return false,'soft sword unequipped'end
    if N.softSword(c)then return true,'soft sword current'end
    if state and state.energy>0 and(mode=='blue_pending'or mode=='blue_active'or mode=='gold')then
        return true,'cross-weapon '..mode
    end
    return false,'soft sword inactive; purple retained offscreen'
end
return M
