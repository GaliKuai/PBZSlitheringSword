-- Explicit manual validation harness. Its energy is synthetic and never grants
-- perfect-counter effects. Normal gameplay cannot call it without the dev key.
local M={}
function M.new(N,C,B,cfg)
    local d={}
    function d:request(c)
        if self.active or not c or not c.alive then return false end
        local target=N.lockedTarget(c)
        if not target then N.log('VALIDATION rejected: lock a living nearby target first');return false end
        local edge,known,why=N.profile(c)
        if not known or not edge then N.log('VALIDATION rejected: '..tostring(why or'no compatible martial weapon'));return false end
        local core=C.new(cfg);core.scope=c.scope;core.now=c.now;core.energy=200
        core.window={tier=2,target=N.ref(target),untilTime=c.now+cfg.pursuitSeconds}
        local adapter={validTarget=N.validTarget}
        adapter.activate=function(cc,t,e,done)
            return N.activate(cc,t,e,function(completed,valid,reason)
                done(completed,valid)
                N.log('VALIDATION event='..tostring(completed)..' reason='..tostring(reason)..' synthetic_energy='..core.energy)
                if completed~='started'then self.active=nil end
            end)
        end
        local bridge=B.new(core,adapter);bridge.scope=c.scope;bridge.edge=edge
        self.active={core=core,bridge=bridge,scope=c.scope}
        self.last=self.active
        N.log('VALIDATION requested target='..tostring(N.path(target))..' weapon='..edge.id..' synthetic_energy=200; no counter qualification claimed')
        local accepted=bridge:choice(c,'pursuit')
        if not accepted then self.active=nil;N.log('VALIDATION rejected before native activation')end
        return accepted
    end
    return d
end
return M
