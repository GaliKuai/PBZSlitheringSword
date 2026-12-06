-- Bound retries to player scope; a new world receives a fresh budget.
local M={}
function M.new(log)
    local s={}
    function s:update(c,widget,draw)
        local scope=c and c.alive and c.scope or nil
        if not scope then pcall(widget.remove,widget);self.scope=nil;return end
        if self.scope~=scope or self.lastTime and c.now<self.lastTime then
            self.scope=scope;self.failures=0;self.retryAt=nil
        end
        self.lastTime=c.now
        if self.failures>=4 or self.retryAt and c.now<self.retryAt then return end
        local ok,why=pcall(draw)
        if ok then self.failures=0;self.retryAt=nil;return end
        self.failures=self.failures+1
        self.retryAt=c.now+2^(self.failures-1)
        pcall(widget.remove,widget)
        log('UI recovery attempt='..self.failures..' error='..tostring(why))
    end
    return s
end
return M
