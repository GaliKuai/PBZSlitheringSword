-- Temporary observation of the existing local pursuit and native debit paths.
local M={}
local ATTRIBUTE='/Script/SGameAttributes.AttributeUtils:ModifyCharacterAttributeValue'
function M.new(N)
    local s={attempts=0,events=0,samples=0,attributeStack={}}
    local function spirit(c)return c.pawn.AttributeSetBase.SpiritShadow.CurrentValue end
    local function emit(message)
        if s.events>=80 then return end
        s.events=s.events+1
        N.log('PURSUIT DEBIT '..message)
    end
    function s:context()
        if not self.active then return end
        local c=N.context()
        if not c or not c.alive or c.scope~=self.active.scope or c.now<self.active.startedAt
            or c.now>self.active.untilTime then self.active=nil;return end
        return c
    end
    function s:input(c,event,detail)
        if event=='accepted' then
            if self.attempts>=4 then return end
            self.attempts=self.attempts+1
            self.active={scope=c.scope,startedAt=c.now,untilTime=c.now+12,spirit=spirit(c)}
            self.samples=0;self.nextSample=nil;self.lastTimeline=nil
        end
        if not self.active or c.scope~=self.active.scope or c.now>self.active.untilTime then return end
        emit(('input=%s attempt=%d t=%.4f spirit=%s %s'):format(
            event,self.attempts,c.now,tostring(spirit(c)),detail or ''))
    end
    function s:update(c)
        local active=self.active
        if not active then return end
        if not c or not c.alive or c.scope~=active.scope or c.now<active.startedAt or c.now>active.untilTime then
            self.active=nil;return
        end
        if self.samples>=80 or self.nextSample and c.now<self.nextSample then return end
        self.samples=self.samples+1;self.nextSample=c.now+.1
        local value=spirit(c)
        if value~=active.spirit then
            local montage=c.asc.LocalAnimMontageInfo
            local ability=montage and N.object(montage.AnimatingAbility)
            local path=N.valid(ability) and N.path(ability:GetClass()) or 'none'
            emit(('change attempt=%d t=%.4f before=%s after=%s ability=%s last_timeline=%s'):format(
                self.attempts,c.now,tostring(active.spirit),tostring(value),tostring(path),self.lastTimeline or 'none'))
            active.spirit=value
        end
    end
    function s:timeline(rawAbility)
        local c=self:context();if not c then return end
        local ability=N.object(rawAbility)
        if not N.valid(ability) or not N.sameRef(N.ref(c.pawn),ability:GetAvatarActorFromActorInfo()) then return end
        local path=N.path(ability:GetClass())
        self.lastTimeline=path
        emit(('timeline attempt=%d t=%.4f spirit=%s class=%s activation=%s'):format(
            self.attempts,c.now,tostring(spirit(c)),tostring(path),tostring(ability.ActivationCount)))
    end
    function s:ended(c,r,cancelled)
        if not self.active or c.scope~=self.active.scope or c.now>self.active.untilTime then return end
        emit(('end serial=%s t=%.4f cancelled=%s before=%s after=%s'):format(
            tostring(r.serial),c.now,tostring(cancelled),tostring(r.spiritBefore),tostring(spirit(c))))
    end
    function s:install()
        if self.ready then return true end
        local fn=N.find(ATTRIBUTE)
        if not fn then return false end
        assert((fn:GetFunctionFlags()&0x400)~=0,'resource attribute hook ABI differs')
        local before=function(_,rawActor,rawAttribute,rawOp,rawValue)
            local entry=false
            local ok,why=pcall(function()
                local c=self:context();if not c then return end
                if not N.sameRef(N.ref(c.pawn),N.object(rawActor)) then return end
                local attribute=N.unwrap(rawAttribute)
                if N.text(attribute.AttributeName)~='SpiritShadow' then return end
                entry={scope=c.scope,before=spirit(c),op=N.unwrap(rawOp),value=N.unwrap(rawValue)}
                emit(('modify_pre t=%.4f before=%s op=%s value=%s'):format(
                    c.now,tostring(entry.before),tostring(entry.op),tostring(entry.value)))
            end)
            self.attributeStack[#self.attributeStack+1]=entry
            if not ok then emit('read failed stage=modify_pre '..tostring(why))end
        end
        local after=function()
            local entry=table.remove(self.attributeStack)
            if not entry then return end
            local ok,why=pcall(function()
                local c=self:context();if not c or c.scope~=entry.scope then return end
                emit(('modify_post t=%.4f before=%s after=%s op=%s value=%s'):format(
                    c.now,tostring(entry.before),tostring(spirit(c)),tostring(entry.op),tostring(entry.value)))
            end)
            if not ok then emit('read failed stage=modify_post '..tostring(why))end
        end
        RegisterHook(ATTRIBUTE,before,after)
        self.before=before;self.after=after;self.ready=true
        return true
    end
    return s
end
return M
