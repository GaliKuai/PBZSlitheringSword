-- Main equipment has two fixed native slots; read those exact indices only.
-- Checking current weapon alone would incorrectly hide the intended blue route.
local M={}
local SWORD='/PBZCombatAsset/ActorData/Players/Hun/Weapon/SlitheringSword/Weapon_Hun_SlitheringSword.Weapon_Hun_SlitheringSword'
function M.read(N,c,state)
    if not c or not c.alive then return false,'player unavailable'end
    local cls=N.find('/Script/SGameCombatSystem.CharacterWeaponsComponent')
    if not N.valid(cls)then return false,'weapon component class unavailable'end
    local weapons=c.pawn:GetComponentByClass(cls)
    if not N.valid(weapons)then return false,'weapon component unavailable'end
    local slot={TagName=FName('Weapon.Slot.Main')}
    local count=weapons:GetSlotWeapons(slot)
    if count==0 then return false,'no main weapon'end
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
    local mode=state and state.mode
    if state and state.energy>0 and(mode=='blue_pending'or mode=='blue_active'or mode=='gold')then
        return true,'cross-weapon '..mode
    end
    return false,'soft sword inactive; purple retained offscreen'
end
return M
