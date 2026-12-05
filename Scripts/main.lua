-- 0.1.0-dev: read-only native evidence probe. Gameplay is intentionally gated
-- until the native contracts listed in docs/原生接入.md are verified.
local dir=debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])')
local cfg=dofile(dir..'config.lua').load(dir..'../config.json')
local core=dofile(dir..'core.lua').new(cfg)
local N={}
function N.valid(o)local ok,v=pcall(function()return o:IsValid()end);return ok and v==true end
function N.unwrap(o)local ok,v=pcall(function()return o:get()end);return ok and v or o end
function N.path(o)if N.valid(o)then return o:GetFullName():match('^[^ ]+ (.+)$')end end
function N.find(path)local o=StaticFindObject(path);if N.valid(o)then return o end end
local function log(s)print('[PBZSlitheringSword] '..tostring(s)..'\n')end
local function player()
    local gi=require('UEHelpers').GetGameInstance()
    if not N.valid(gi)or #gi.LocalPlayers<1 then return end
    local lp=N.unwrap(gi.LocalPlayers[1]);local pc=lp.PlayerController
    if N.valid(pc)and N.valid(pc.Pawn)then return pc.Pawn end
end
local pinned,registered,counts={},{},{}
local function owned(a)
    if not N.valid(a)then return false end
    local p=player();if not p then return false end
    local avatar=a:GetAvatarActorFromActorInfo()
    return N.valid(avatar)and avatar:GetAddress()==p:GetAddress()
end
local paths={
    {id='timeline',path='/Script/LegoAbility.LegoAbility:PlayTimeline'},
    {id='ability_end',path='/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:K2_OnEndAbility'},
    {id='impact',path='/PBZDeflectSystem/BPL_DeflectUtils.BPL_DeflectUtils_C:Play Impact',argument=true},
    {id='gameplay_event',path='/Script/GameplayAbilities.GameplayAbility:SendGameplayEvent'},
}
local attempts=0
LoopInGameThreadWithDelay(1000,function()
    attempts=attempts+1
    for _,row in ipairs(paths)do
        if not registered[row.id]and N.find(row.path)then
            local fn=function(context,arg)
                local ok,err=pcall(function()
                    local a=N.unwrap(row.argument and arg or context)
                    if not owned(a)then return end
                    local path=N.path(a)or''
                    if not path:find('SlitheringSword',1,true)and row.id~='impact'then return end
                    counts[row.id]=(counts[row.id]or 0)+1
                    if counts[row.id]<=5 then log('OBSERVED '..row.id..' '..path)end
                end)
                if not ok and not row.error then row.error=true;log('PROBE ERROR '..row.id..' '..tostring(err))end
            end
            pinned[#pinned+1]=fn
            local ok,err=pcall(RegisterHook,row.path,fn)
            if ok then registered[row.id]=true;log('REGISTERED '..row.id..'; trigger unproven')
            else registered[row.id]='failed';log('REGISTER FAILED '..row.id..' '..tostring(err))end
        end
    end
    if attempts>=6 then
        for _,row in ipairs(paths)do if not registered[row.id]then log('UNAVAILABLE '..row.id)end end
        log('DEVELOPMENT GATE CLOSED: native combat contracts unverified; no gameplay writes, scans or automatic rewards')
        return true
    end
    return false
end)
log('0.1.0-dev evidence probe started; gameplay disabled; config loaded once')
