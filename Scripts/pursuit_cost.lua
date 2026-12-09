-- The accepted pursuit input owns a half-second SpiritShadow cost window.
local M={}
local MODIFY='/Script/SGameAttributes.AttributeUtils:ModifyCharacterAttributeValue'
function M.new(N)
    local s={}
    function s:begin(c)
        assert(self.ready,'pursuit cost hook unavailable')
        assert(c and c.alive,'pursuit player unavailable')
        local lease={scope=c.scope,pawn=N.ref(c.pawn),startedAt=c.now,lastTime=c.now,untilTime=c.now+.5}
        local previous=self.lease
        self.lease=lease
        return lease,previous
    end
    function s:rollback(lease,previous)
        if self.lease==lease then self.lease=previous end
    end
    function s:update(c)
        local lease=self.lease
        if not lease then return end
        if not c or not c.alive or c.scope~=lease.scope or c.now<lease.lastTime or c.now>lease.untilTime
            or not N.sameRef(lease.pawn,c.pawn) then self.lease=nil;return end
        lease.lastTime=c.now
        return lease
    end
    function s:install()
        if self.ready then return true end
        local fn=N.find(MODIFY)
        if not fn then return false end
        assert((fn:GetFunctionFlags()&0x400)~=0,'pursuit cost hook ABI differs')
        local before=function(_,rawActor,rawAttribute,rawOp,rawValue)
            if not self.lease then return end
            local ok,why=pcall(function()
                local c=N.context()
                local lease=self:update(c)
                if not lease or not N.sameRef(lease.pawn,N.object(rawActor)) then return end
                if N.text(N.unwrap(rawAttribute).AttributeName)~='SpiritShadow' or N.unwrap(rawOp)~=0 then return end
                local value=N.unwrap(rawValue)
                if type(value)~='number' or value>=0 or value~=value or value==-math.huge then return end
                rawValue:set(0)
                assert(N.unwrap(rawValue)==0,'pursuit cost zero readback differs')
                N.log('PURSUIT COST blocked SpiritShadow delta='..value..' elapsed='..tostring(c.now-lease.startedAt))
            end)
            if not ok then N.log('PURSUIT COST failed: '..tostring(why))end
        end
        RegisterHook(MODIFY,before,function()end)
        self.callback=before;self.ready=true
        return true
    end
    return s
end
return M
