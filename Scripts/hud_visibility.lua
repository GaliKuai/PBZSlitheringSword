-- Follow the known native player-health widget, including its fade ancestors.
-- Exact layout getter / named field only; no object or widget searches.
local M={}
function M.read(N,c,Equipment,state,blueBinding)
    if not c or not c.alive then return 0,'player unavailable' end
    if Equipment then
        local equipped,reason=Equipment.read(N,c,state,blueBinding)
        if not equipped then return 0,reason end
    end
    local lib=N.find('/Script/ProjectPBZ.Default__PBZHUDLayout')
    if not N.valid(lib)then return 0,'layout library unavailable'end
    local layout=lib:GetHUDLayout(c.pawn)
    if not N.valid(layout)then return 0,'layout unavailable'end
    local owner=layout:GetOwningPlayer()
    if not N.valid(owner)or owner:GetAddress()~=c.pc:GetAddress()then return 0,'layout owner mismatch'end
    local bar=layout.WB_PlayerHPBar_82
    if not N.valid(bar)then return 0,'native health widget unavailable'end
    local function opacity(widget)
        local v=widget:GetVisibility()
        if v==1 or v==2 then return 0 end -- Collapsed / Hidden
        local a=widget:GetRenderOpacity()
        assert(type(a)=='number'and a==a,'invalid native widget opacity')
        return math.max(0,math.min(1,a))
    end
    local alpha=opacity(layout)
    -- Read only the already identified health widget's parent links. This is
    -- bounded ancestry, not a search for widgets. Fail closed on an odd cycle.
    local node=bar;local seen={}
    for _=1,16 do
        local address=node:GetAddress()
        if seen[address]then return 0,'native hierarchy cycle'end
        seen[address]=true
        if address~=layout:GetAddress()then alpha=alpha*opacity(node)end
        if alpha<=0 then return 0,'native hidden'end
        node=node:GetParent()
        if not N.valid(node)then return alpha,'native visible'end
    end
    return 0,'native hierarchy exceeds bound'
end
return M
