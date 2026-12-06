-- The live and test meters share the same native counter and pursuit path.
-- Post-counter protection is granted only for a valid pursuit opportunity.
local M={}
local QTE_DELAY=0.5
function M.new(N,C,B,cfg,protection,liveCore,red)
    local s={armed=false,note=''}
    local function restoreFrame(cast)
        local ok,why=pcall(N.restoreCounterFrame,cast.id)
        if not ok then N.log('COUNTER frame restore failed: '..tostring(why))end
    end
    function s:clear(reason,c)
        if red then red:clear(self.core) end
        if self.cast then
            restoreFrame(self.cast)
            protection:endCounter(self.cast.id)
        end
        if self.armed then N.restore(c)end
        if self.core then
            self.core:settlePursuitPayment(self.core.pursuitPayment,false)
            self.core.counter=nil
            self.core.window=nil
            self.core.selection=nil
            self.core.protected=false
            if self.core.mode=='pursuit' then self.core.mode='purple' end
        end
        self.armed=false;self.cast=nil;self.core=nil;self.bridge=nil;self.note=reason;self.testTier=nil;self.switchOffer=nil
        N.log('WINDOW cleared: '..tostring(reason))
    end
    local function bind(self,c,tier)
        self.armed=true;self.testTier=tier;self.scope=c.scope
        local state=tier and C.new(cfg) or liveCore
        if red then state.goldRuntimeReady=self.goldReady==true end
        if tier then state.scope=c.scope;state.now=c.now;state.energy=tier*100 end
        self.core=state
        self.bridge=B.new(state,{validTarget=N.validTarget,activate=function(cc,t,edge,done)
            if t.kind=='red' then return red and red:activate(cc,state,t,done) or false end
            t.interruptCurrent=true
            return N.activate(cc,t,edge,function(completed,valid,reason,keepPayment)
                done(completed,valid,keepPayment)
                if self.core~=state then return end
                self.note=completed=='started'and'追击中'or completed==true and'追击完成'or'追击取消'
                N.log('WINDOW pursuit event='..tostring(completed)..' reason='..tostring(reason)
                    ..' energy='..state.energy..' keep_payment='..tostring(keepPayment==true))
            end)
        end})
        self.bridge.scope=c.scope
        self.note='等待完美借力打力'
    end
    function s:enableLive(c)
        if liveCore and not self.armed and c and c.alive and c.scope==liveCore.scope and N.softSword(c) then
            bind(self,c)
        end
    end
    function s:arm(c,oneSegment)
        if not c or not c.alive or not N.softSword(c)then N.log('WINDOW arm rejected: equip SlitheringSword first');return false end
        if self.cast or N.pursuit.pending or self.core and (self.core.window or self.core.mode=='red_dance') then
            N.log('WINDOW arm rejected: native cast or choice in progress')
            return false
        end
        local tier
        if oneSegment then tier=1
        elseif not self.testTier or self.testTier==1 then tier=2
        elseif self.testTier==2 then tier=3 end
        if self.armed then self:clear(tier and 'test mode changed' or 'test mode ended',c) end
        if not tier then self:enableLive(c);return true end
        bind(self,c,tier)
        local edge,known,why=N.profile(c)
        self.note=(tier==1 or known) and '等待完美借力打力' or '等待武装信息就绪'
        N.log('WINDOW equipment known='..tostring(known)..' weapon='..tostring(edge and edge.id)..' reason='..tostring(why))
        N.log('WINDOW armed tier='..tier..' synthetic_energy='..self.core.energy)
        return true
    end
    function s:chooseRed(c,offer,source)
        if not red or not red.ready or not offer or not self:touch(c) or self.core:redOffer(c.now)~=offer then
            return false
        end
        if self.cast then
            if offer.input or self.cast.pursuitChosen then return false end
            offer.input=source
            N.log('RED input buffered during counter source='..source)
            return true
        end
        offer.input=nil
        N.log('RED input received source='..source)
        red.lastActivationFailure=nil
        local accepted=self.bridge:choice(c,'red')
        if not accepted then
            local w=self.core.window
            N.log('RED input rejected: '..tostring(red.lastActivationFailure or 'choice reservation or activation failed')
                ..' mode='..tostring(self.core.mode)..' energy='..tostring(self.core.energy)
                ..' selection='..tostring(self.core.selection~=nil)..' window='..tostring(w~=nil)
                ..' tier='..tostring(w and w.tier)..' now='..tostring(self.core.now)
                ..' deadline='..tostring(w and w.untilTime))
        end
        return accepted
    end
    function s:touch(c)
        if not self.armed then return false end
        if not c or not c.alive or c.scope~=self.scope or c.now<self.core.now or not N.softSword(c)then self:clear('death/world/weapon changed',c);return false end
        self.core:advance(c.now);return true
    end
    function s:offerBlueSwitch(c)
        if not self.blueReady or not self:touch(c) then return end
        return self.core:blueOffer()
    end
    function s:commitBlueSwitch(c,state,offer,weapon)
        if self.core~=state or not c or not c.alive or c.scope~=self.scope then return false end
        state:advance(c.now)
        if not state:confirmBlueSwitch(offer,weapon) then return false end
        self:clear('blue switch confirmed',c)
        return true
    end
    function s:begin(c,ability,count)
        if not self:touch(c)or self.cast or type(count)~='number'then return false end
        local ref=N.ref(ability);if not ref then return false end
        local id=ref.path..'@'..ref.address..'/'..count
        if not self.core:beginCounter(id)then return false end
        self.cast={ref=ref,count=count,id=id};self.note='借力打力中'
        N.log('WINDOW counter begin activation='..count..' frozen_tier='..self.core.counter.tier)
        return true
    end
    function s:perfect(c,ability,count,target,bullet)
        if not self:touch(c)then return false end
        local cast=self.cast
        if not cast or cast.count~=count or not N.sameRef(cast.ref,ability)or cast.success then return false end
        local targetRef,bulletRef=N.ref(target),N.ref(bullet)
        if not targetRef or not bulletRef then return false end
        local tier=self.core.counter.tier
        if tier<1 then return false end
        local edge,known,why
        if tier>=2 then edge,known,why=N.profile(c) end
        if not self.core:counterSuccess(cast.id,targetRef,edge~=nil)then return false end
        cast.success=true;cast.edge=edge;cast.target=targetRef;cast.bullet=bulletRef
        cast.unknownLoadout=tier>=2 and known~=true
        cast.damageMultiplier=not cast.unknownLoadout and self.core:counterDamageMultiplier(cast.id) or 1
        if self.blueReady and tier==3 and edge and not cast.unknownLoadout then
            self.core.counter.blueChoice={}
        end
        if red and red.ready and tier==3 and edge and not cast.unknownLoadout then
            cast.redChoice={showAt=c.now}
            self.core.counter.redChoice=cast.redChoice
            N.log('RED choice opened at perfect guard activation='..count)
        end
        self.note='完美反击中'
        protection:grantCounter(c,cast.id,cfg.counterTakenMultiplier)
        if cast.unknownLoadout then
            N.log('WINDOW weapon eligibility unresolved: '..tostring(why))
        end
        N.log('WINDOW counter perfect target='..targetRef.path..' activation='..count..
            ' weapon='..tostring(edge and edge.id)..' damage_multiplier='..cast.damageMultiplier)
        if edge then cast.showAt=c.now+QTE_DELAY end
        if edge and N.validTarget(c,targetRef) then
            cast.offer={target=targetRef,tier=tier,showAt=cast.showAt}
            N.log('WINDOW early QTE available activation='..count)
        end
        return true
    end
    function s:ended(c,ability,count,cancelled)
        local cast=self.cast
        if not cast or cast.count~=count or not N.sameRef(cast.ref,ability)then return false end
        local counter=self.core.counter
        if self.switchOffer and counter and counter.blueChoice==self.switchOffer
            and c and c.alive and c.scope==self.scope and c.now>=self.core.now then
            self.core:advance(c.now)
        elseif not self:touch(c) then return false end
        self.cast=nil;self.bridge.edge=cast.edge
        restoreFrame(cast)
        protection:endCounter(cast.id)
        local offer=cast.offer
        local sameFrameInput=offer and offer.inputAt==c.now
        local forcedHandoff=cancelled and offer and offer.buffered and (cast.interrupting or sameFrameInput)
        if forcedHandoff then
            N.log('WINDOW accepted pursuit interruption activation='..count
                ..' source='..(cast.interrupting and 'explicit cancel' or 'same frame as QTE input'))
        end
        local allowRedOnCancel=red and red.ready and not cast.unknownLoadout and not cast.pursuitChosen
        local result=self.core:finishCounter(cast.id,cast.unknownLoadout or cancelled and not forcedHandoff,allowRedOnCancel)
        local pursuitWindow=self.core.window
        if not pursuitWindow then self.core:settlePursuitPayment(cast.offer,false) end
        if pursuitWindow and pursuitWindow.redOnly then
            pursuitWindow.showAt=c.now
            self.note='B · 剑花如盾'
            N.log('RED window opened after cancelled counter activation='..count..' seconds='..cfg.choiceSeconds)
        elseif pursuitWindow then
            local canPursue=N.validTarget(c,pursuitWindow.target) and N.equipped(c,cast.edge)
            if not canPursue then
                self.core:settlePursuitPayment(cast.offer,false)
                if cast.offer then cast.offer.buffered=nil end
                if not pursuitWindow.blueChoice and (not red or pursuitWindow.tier~=3) then
                    self.core.window=nil
                    self.note='追击条件已失效'
                    N.log('WINDOW opening rejected: target or equipped Shadow Arm changed')
                    return false
                end
                pursuitWindow.pursuitUnavailable=true
            end
            if cast.offer then
                -- Keep the same prompt and input identity through recovery.
                cast.offer.untilTime=pursuitWindow.untilTime
                cast.offer.pursuitUnavailable=pursuitWindow.pursuitUnavailable
                cast.offer.blueChoice=pursuitWindow.blueChoice
                pursuitWindow=cast.offer
                self.core.window=pursuitWindow
            end
            pursuitWindow.showAt=cast.showAt
            pursuitWindow.untilTime=pursuitWindow.untilTime+math.max(0,pursuitWindow.showAt-c.now)
            self.note=pursuitWindow.buffered and '正在接出追击' or '追击窗口'
            N.log('WINDOW opened tier='..pursuitWindow.tier..' target='..pursuitWindow.target.path
                ..' seconds='..(pursuitWindow.untilTime-c.now))
            if canPursue then protection:grant(c) end
        elseif result and cast.success then
            self.note='反击完成，消耗一格'
            N.log('WINDOW counter spent one segment activation='..count..' energy='..self.core.energy)
        else self.note=cancelled and '反击取消' or cast.unknownLoadout and '武装资格未确认，势能保留' or '未触发完美借力打力'end
        if pursuitWindow and cast.redChoice and not cast.pursuitChosen then
            pursuitWindow.redChoice=cast.redChoice
            cast.redChoice.untilTime=pursuitWindow.untilTime
        end
        return result
    end
    function s:choose(c,offer,receivedInput)
        if not self:touch(c)then return false end
        local cast=self.cast
        if offer and cast and offer==cast.offer then
            if c.now<offer.showAt then return false end
            if cast.redChoice and cast.redChoice.input then return false end
            if offer.buffered or not N.validTarget(c,offer.target) or not N.equipped(c,cast.edge) then return false end
            if not self.core:payPursuit(offer) then return false end
            offer.buffered=true
            if receivedInput then offer.inputAt=c.now end
            cast.pursuitChosen=true
            self.note='正在接出追击'
            N.log('WINDOW paid on pursuit input activation='..cast.count..' energy='..self.core.energy)
            return true
        end
        local w=self.core.window
        if not w or (offer and offer~=w) or w.pursuitUnavailable or self.core.selection or (w.showAt and c.now<w.showAt)
            or w.redChoice and w.redChoice.input then return false end
        if not N.validTarget(c,w.target) or not N.equipped(c,self.bridge.edge) then
            self.core:settlePursuitPayment(w,false)
            if w.blueChoice or red and w.tier==3 then
                w.pursuitUnavailable=true
                w.buffered=nil
            else
                self.core.window=nil
            end
            return false
        end
        if not self.core:payPursuit(w) then return false end
        if not w.buffered then N.log('WINDOW paid on pursuit input energy='..self.core.energy) end
        if receivedInput then
            w.buffered=true
            return true
        end
        w.buffered=nil
        self.note='追击窗口'
        local accepted=self.bridge:choice(c,'pursuit')
        if not accepted then
            self.core:settlePursuitPayment(w,false)
            N.log('WINDOW pursuit rejected: no valid unexpired choice')
        end
        return accepted
    end
    function s:interrupt(c,offer)
        local cast=self.cast
        if not cast or cast.offer~=offer or not offer.buffered or cast.interruptAttempted then return end
        if not self:touch(c) then return end
        cast.interruptAttempted=true
        -- The exact same owner, instance and generation must report its end
        -- inside this native cancel call. Ordinary cancellations stay final.
        cast.interrupting=true
        local ok,accepted,reason=pcall(N.interruptCounter,c,cast,offer.target)
        cast.interrupting=nil
        if not ok or not accepted then
            N.log('WINDOW pursuit interruption unconfirmed: '..tostring(ok and reason or accepted))
        end
    end
    function s:rejectPursuit(offer,reason)
        local cast=self.cast
        if not self.core or not offer.buffered
            or (self.core.window~=offer and (not cast or cast.offer~=offer)) then return end
        self.core:settlePursuitPayment(offer,false)
        offer.buffered=nil
        offer.inputAt=nil
        if cast and cast.offer==offer then
            cast.pursuitChosen=nil
            cast.interruptAttempted=nil
        end
        N.log('WINDOW pursuit handoff rejected; cost refunded reason='..reason)
    end
    function s:update(c)
        if not self:touch(c)then return end
        local cast=self.cast
        if cast and cast.offer and not N.validTarget(c,cast.offer.target) then
            self.core:settlePursuitPayment(cast.offer,false)
            cast.offer=nil
            self.note='追击目标已失效'
        end
        local w=self.core.window
        if w and not w.pursuitUnavailable and not self.core.selection and not N.validTarget(c,w.target) then
            self.core:settlePursuitPayment(w,false)
            if w.blueChoice or red and w.tier==3 then
                w.pursuitUnavailable=true
                w.buffered=nil
                self.note='B · 剑花如盾'
            else
                self.core.window=nil
                self.note='目标失效，追击取消'
            end
            N.log('WINDOW target invalid; no fee')
        elseif not w and not self.cast and self.note=='追击窗口'then self.note='窗口已结束，势能保留'end
    end
    function s:closePrompt()
        if self.cast then
            self.core:settlePursuitPayment(self.cast.offer,false)
            self.cast.offer=nil
        end
        if self.core and self.core.window and not self.core.selection then
            local w=self.core.window
            self.core:settlePursuitPayment(w,false)
            if w.blueChoice or red and w.tier==3 then
                w.pursuitUnavailable=true
                w.buffered=nil
            else
                self.core.window=nil
            end
            self.note='追击QTE不可用，势能保留'
        end
    end
    function s:prompt(c)
        if not self.testTier or not c then return ''end
        local core=self.core;local w=core.window
        local message=self.note
        if core:redOffer(c.now) then
            message='B · 剑花如盾'
        elseif w and w.showAt and c.now<w.showAt then
            message='完美反击'
        elseif w and not w.pursuitUnavailable and not core.selection and not w.buffered then
            message='追击 · 影之武装'
        elseif self.cast and self.cast.offer and c.now>=self.cast.offer.showAt and not self.cast.offer.buffered then
            message='追击 · 按影之武装立即接招'
        end
        return string.format('追击窗口测试 · 势能 %.0f/300\n%s',core.energy,message)
    end
    return s
end
return M
