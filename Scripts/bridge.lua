-- The native boundary is deliberately capability based: a registered callback
-- is not evidence that a native operation has been implemented or validated.
local M={}
function M.new(core,native)
    local b={core=core,native=native,scope=nil,casts={},pending={},stopped=false}
    local function need(name)assert(type(native[name])=='function','missing native contract: '..name);return native[name]end
    function b:clear(reason,scope)
        need('restore')()
        self.casts={};self.pending={};self.scope=scope;core:reset(reason,scope)
    end
    function b:tick(c)
        if self.stopped then return end
        if not c or not c.alive then
            if self.scope then self:clear('death or world unavailable')end;return
        end
        if self.scope~=c.scope then self:clear('world or player changed',c.scope);core.now=c.now end
        core:advance(c.now)
        core:setLB(c.rawLB)
        local stanceEligible=c.softSword and not c.breaking and not c.executing
        if core.locked and (not stanceEligible or c.crouchPressed)then core:interruptStance('other_action')end
        -- The authenticated B input adapter owns toggling. Physical LB cannot
        -- create a persistent stance through the generic boundary tick.
        need('stance')(c,core.locked and not c.breaking,core.rawLB)
        need('effects')(c,core:buffs(c.weapon))
        need('hud')(c,core)
    end
    function b:counterBegin(c,ability,id)
        if self.stopped or not c.softSword or c.scope~=self.scope then return false end
        if not need('counterReady')(c)then return false end
        if not core:beginCounter(id)then return false end
        self.casts[id]={ability=ability,scope=c.scope};return true
    end
    function b:perfectCounter(c,id,target)
        local cast=self.casts[id];if not cast or cast.scope~=c.scope then return false end
        -- Entry readiness must include guaranteed interruption and protection,
        -- rather than declaring a successful enhanced counter with no effects.
        local edge,resolved=need('usableEdge')(c,target)
        if resolved~=true then return false end -- unknown is not "no edge"
        if not core:counterSuccess(id,target,edge~=nil)then return false end
        cast.edge=edge;cast.target=target
        local ok,err=pcall(function()need('interrupt')(c,id,target);need('effects')(c,core:buffs(c.weapon))end)
        if not ok then self.stopped=true;self:clear('native counter failure');error(err)end
        return true
    end
    function b:counterEnd(c,id,cancelled)
        local cast=self.casts[id];if not cast or cast.scope~=c.scope then return false end
        self.edge=cast.edge;self.casts[id]=nil
        local result=core:finishCounter(id,cancelled);need('effects')(c,core:buffs(c.weapon));return result
    end
    function b:choice(c,kind,weapon)
        if c.scope~=self.scope then return false end
        local w=core.window;local target=w and w.target
        local valid=kind=='pursuit' and target and need('validTarget')(c,target,core.cfg.pursuitRange)
        local t=core:requestChoice(kind,valid,weapon);if not t then return false end
        -- The native activation may call back synchronously. Queue completion
        -- until confirmChoice has committed the corresponding state transition.
        self.pending[t.id]={token=t,scope=c.scope,arming=true,results={}}
        local ok,accepted=pcall(need('activate'),c,t,self.edge,function(completed,targetValid,keepPayment)
            local p=self.pending[t.id];if not p or p.scope~=self.scope then return end
            if p.arming then p.results[#p.results+1]={completed,targetValid,keepPayment};return end
            self:choiceEnd(t,completed,targetValid,keepPayment)
        end)
        local p=self.pending[t.id]
        if not ok or(accepted~=true and accepted~='pending')then
            core:confirmChoice(t,false);self.pending[t.id]=nil;return false
        end
        if accepted==true then core:confirmChoice(t,true);p.started=true end
        p.arming=false
        for _,result in ipairs(p.results)do self:choiceEnd(t,result[1],result[2],result[3])end
        p.results={}
        return true
    end
    function b:choiceEnd(t,completed,targetValid,keepPayment)
        local p=self.pending[t.id];if not p then return end
        if completed=='started'then
            if not p.started then p.started=core:confirmChoice(t,true)end
            return
        end
        if not p.started then
            if completed==true then return end -- end without native activation is not proof
            core:confirmChoice(t,false);self.pending[t.id]=nil;return
        end
        self.pending[t.id]=nil
        if t.kind=='pursuit'then core:finishPursuit(t,completed,targetValid,keepPayment)
        elseif t.kind=='red'then core:finishDance(completed)end
    end
    function b:damageBegin(c,segment,weapon,eligible,isCounter,castId)
        if self.stopped or c.scope~=self.scope or not need('damageReady')(c)then return end
        local plan=core:planHit(segment,weapon,eligible,isCounter,castId)
        if plan then need('damage')(c,segment,plan.hp,plan.shachi)end
        return plan
    end
    function b:damageEnd(c,segment,actualDamage)
        if c.scope~=self.scope then return false end
        return core:confirmHit(segment,type(actualDamage)=='number'and actualDamage>0)
    end
    function b:segmentEnd(c,segment)if c.scope==self.scope then core:closeHit(segment)end end
    return b
end
return M
