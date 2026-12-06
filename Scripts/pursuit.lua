-- One native pursuit transaction. A matching activation authenticates the
-- move even if its end callback carries a cancellation flag.
local M={}
function M.new(N)
    local p={serial=0}
    local function finish(self,ok,reason,keepPayment)
        local r=self.pending;if not r then return end
        self.pending=nil
        N.release(r)
        r.done(ok,ok,reason,keepPayment)
    end
    function p:request(c,token,edge,done)
        if self.pending or token.kind~='pursuit' or not edge or edge.scope~=c.scope then return false end
        local target=N.resolve(token.target)
        if not target or not N.equipped(c,edge)or not N.validTarget(c,target,'before')then return false end
        self.serial=self.serial+1
        local r={serial=self.serial,scope=c.scope,token=token,target=N.ref(target),edge=edge,done=done,
            requestedAt=c.now,ackDeadline=c.now+1,finishDeadline=c.now+30,dispatching=true}
        self.pending=r -- retain before an engine call that can callback immediately
        local ok,err=pcall(function()N.dispatch(c,target,edge,r)end)
        r.dispatching=false
        if not ok then
            if self.pending==r then finish(self,false,'dispatch failed: '..tostring(err))end
            return false
        end
        -- A void PlayExactExecution return proves no activation. Native hooks
        -- below acknowledge activation; the bridge keeps its choice reserved.
        return 'pending'
    end
    function p:activated(c,a,info)
        local r=self.pending
        if not r or r.ability or c.scope~=r.scope or c.now>r.ackDeadline then return false end
        local matches,reason=N.matches(c,a,info,r)
        if not matches then r.lastReject=reason or'identity mismatch';return false end
        r.ability=N.ref(a);r.activation=info.activation;r.started=true
        r.done('started',true)
        return true
    end
    function p:ended(c,a,info,cancelled)
        local r=self.pending
        if not r or not r.started or c.scope~=r.scope or not N.sameRef(r.ability,a)
            or info.activation~=r.activation then return false end
        -- Activation already authenticated class, source, executor and target.
        -- Blueprint cleanup may clear those fields before this post callback.
        if N.ended then
            local recorded,why=pcall(N.ended,c,r,cancelled)
            if not recorded and N.log then N.log('PURSUIT ended record failed: '..tostring(why))end
        end
        if r.cancelReason then finish(self,false,r.cancelReason)
        elseif cancelled then finish(self,false,'native cancelled after verified start',true)
        elseif N.completed and not N.completed(c,r)then finish(self,false,'native completion audit failed')
        else finish(self,true,'native completed')end
        return true
    end
    function p:update(c)
        local r=self.pending;if not r then return end
        if not c or not c.alive or c.scope~=r.scope then finish(self,false,'lifecycle changed');return end
        if not r.started then
            local target=N.resolve(r.target)
            if not target or not N.equipped(c,r.edge)or not N.validTarget(c,target,'before')then finish(self,false,'target or equipment invalid');return end
            if c.now>=r.ackDeadline then finish(self,false,'activation unconfirmed')end
        elseif c.now>=r.finishDeadline then
            -- Cancel only our confirmed instance+activation, never another cast.
            self:cancel(c,'completion timeout')
        end
    end
    function p:cancel(c,reason)
        local r=self.pending;if not r then return end
        r.cancelReason=reason or 'cancelled'
        if c and c.scope==r.scope and r.started then N.cancelOwned(c,r)end
        if self.pending==r then finish(self,false,r.cancelReason) end
    end
    return p
end
return M
