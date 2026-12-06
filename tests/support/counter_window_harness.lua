-- Synthetic meter selection belongs only to offline fixtures.
local M={}
function M.attach(window,W,C,B,cfg,N,protection,live,red)
    function window:arm(c,oneSegment)
        if not c or not c.alive or not N.softSword(c) then return false end
        if self.cast or N.pursuit.pending or self.core and (self.core.window or self.core.mode=='red_dance') then return false end
        local tier
        if oneSegment then tier=1
        elseif not self.testTier or self.testTier==1 then tier=2
        elseif self.testTier==2 then tier=3 end
        if self.armed then self:clear('offline fixture changed',c) end
        local state=live
        if tier then
            state=C.new(cfg);state.scope=c.scope;state.now=c.now;state.energy=tier*100
        end
        local fresh=W.new(N,C,B,cfg,protection,state,red)
        for key,value in pairs(fresh)do
            if type(value)=='function' then self[key]=value end
        end
        self.testTier=tier
        self:enableLive(c)
        return true
    end
    return window
end
return M
