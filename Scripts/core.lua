-- Pure event reducer. Native object access belongs to the adapter, never here.
local M={CAPACITY=300,SEGMENT=100}
local RED_GOLD_WINDOW_SECONDS=.5
local GOLD_HIT_COOLDOWN=.3
local gains={guard='gainPerfectGuard',dodge='gainPerfectDodge',blue='gainPerfectBlue',red='gainPerfectRed'}
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
function M.new(config)
    local s={cfg=config,generation=0,sequence=0}
    local function setStanceLocked(locked,reason,detail)
        local changed=(s.locked==true)~=locked
        s.locked=locked
        if changed and s.onStanceChanged then s.onStanceChanged(locked,reason,detail) end
    end
    function s:reset(reason,scope)
        setStanceLocked(false,'core_reset',reason)
        self.generation=self.generation+1;self.scope=scope;self.reason=reason
        self.mode='purple';self.energy=0;self:resetStanceInput()
        self.counter=nil;self.window=nil;self.selection=nil;self.pursuitPayment=nil;self.protected=false
        self.charge=0;self.pending=0;self.goldLeft=0;self.goldUntil=nil;self.boundWeapon=nil;self.blueSwitchCasting=nil
        self.redGoldUntil=nil
        self.goldNextSpendAt=0
        self.goldInputHeld=false
        self.swordEquipment=nil
        self.awards={};self.awardQueue={};self.groups={};self.groupCount=0
        self.executions={};self.redExecution=nil;self.now=0
    end
    function s:resetStanceInput()
        self.rawLB=false
    end
    function s:interruptStance(reason,detail)
        setStanceLocked(false,reason or 'core_interrupt',detail)
    end
    function s:setStanceToggle(enabled,reason)
        setStanceLocked(enabled==true and self.cfg.stanceToggleEnabled~=false,reason or 'stance_toggle')
    end
    function s:wantsStance()return self.locked or self.rawLB end
    function s:tier()return math.floor((self.energy+1e-8)/100)end
    function s:attackSpeed(redMultiplier)
        return (self.energy>M.SEGMENT and 1+(self.cfg.passiveAttackSpeedBonus or .2)or 1)*(redMultiplier or 1)
    end
    local function gainEnergy(amount)
        local previousTier=s:tier()
        s.energy=clamp(s.energy+amount,0,M.CAPACITY)
        return true,previousTier,s:tier()
    end
    function s:award(kind,eventId,borrowedForce)
        local key=gains[kind]
        if not key or not eventId or borrowedForce or self.mode~='purple' or self.awards[eventId]then return false end
        self.awards[eventId]=true;self.awardQueue[#self.awardQueue+1]=eventId
        if #self.awardQueue>256 then self.awards[table.remove(self.awardQueue,1)]=nil end
        return gainEnergy(self.cfg[key])
    end
    function s:beginCounter(castId)
        if not castId or self.mode~='purple' or self.counter or self.window or self.selection then return false end
        self.counter={id=castId,tier=self:tier(),success=false};return true
    end
    function s:counterSuccess(castId,target,hasEdge)
        local c=self.counter
        if not c or c.id~=castId or c.success or c.tier<1 then return false end
        c.success=true;c.target=target;c.hasEdge=hasEdge==true;self.protected=true;return true
    end
    function s:counterDamageMultiplier(castId)
        local c=self.counter
        return c and c.id==castId and c.success and c.tier>=2 and not c.hasEdge and self.cfg.noEdgeCounterMultiplier or 1
    end
    function s:finishCounter(castId,cancelled,allowRedOnCancel)
        local c=self.counter;if not c or c.id~=castId then return false end
        self.protected=false;self.counter=nil
        if not c.success then return false end
        if c.blueChoice then c.blueChoice.untilTime=self.now+self.cfg.choiceSeconds end
        if cancelled then
            if (not allowRedOnCancel and not c.blueChoice) or c.tier~=3 or not c.hasEdge then return false end
            self.window={tier=3,target=c.target,untilTime=self.now+self.cfg.choiceSeconds,
                redOnly=true,pursuitUnavailable=true,blueChoice=c.blueChoice}
            return true
        end
        if c.tier==1 or not c.hasEdge then self.energy=math.max(0,self.energy-100);return true end
        local duration=c.tier==3 and self.cfg.choiceSeconds or self.cfg.pursuitSeconds
        self.window={tier=c.tier,target=c.target,untilTime=self.now+duration,blueChoice=c.blueChoice};return true
    end
    function s:payPursuit(offer)
        if not offer then return false end
        if self.pursuitPayment==offer then return true end
        if self.pursuitPayment or self.energy<M.SEGMENT then return false end
        self.energy=self.energy-M.SEGMENT
        self.pursuitPayment=offer
        return true
    end
    function s:settlePursuitPayment(offer,completed)
        if not offer or self.pursuitPayment~=offer then return false end
        self.pursuitPayment=nil
        if not completed then self.energy=math.min(M.CAPACITY,self.energy+M.SEGMENT) end
        return true
    end
    function s:redOffer(now)
        local w=self.window
        local offer=w and w.redChoice or self.counter and self.counter.redChoice
        if self.mode=='purple' and offer and not (w and w.buffered)
            and not self.selection and self.energy>=M.CAPACITY and now>=offer.showAt
            and (w and w.ultimateHeld or not offer.untilTime or now<offer.untilTime) then
            return offer
        end
    end
    function s:blueOffer()
        local w=self.window
        local active=self.counter
        local redOffer=w and w.redChoice or active and active.redChoice
        if self.mode~='purple' or self.energy<M.CAPACITY or self.selection or self.pursuitPayment
            or redOffer and redOffer.input then return end
        if w and w.blueChoice and (w.ultimateHeld or self.now<w.untilTime and self.now<w.blueChoice.untilTime)then return w.blueChoice end
        return active and active.blueChoice
    end
    function s:confirmBlueSwitch(offer,weapon)
        if not offer or offer~=self:blueOffer() or not weapon or weapon=='SlitheringSword' then return false end
        self.window=nil
        self.mode='blue_pending'
        self.pending=self.cfg.bluePendingSeconds
        self.blueSwitchCasting=nil
        self.charge=0
        self.boundWeapon=weapon
        return true
    end
    -- Native activation commits the route. A rejected activation releases it
    -- without extending the original deadline.
    function s:requestChoice(kind,targetValid,weapon)
        local w=self.window
        if not w or self.selection or not w.ultimateHeld and self.now>=w.untilTime then return end
        if kind~='pursuit'and kind~='red'and kind~='blue'then return end
        if w.ultimateChoice and kind=='pursuit'then return end
        if w.redOnly and kind~='red' then return end
        if kind~='pursuit'and(w.tier~=3 or self.energy<300)then return end
        if kind=='pursuit'and not targetValid then
            self:settlePursuitPayment(w,false)
            self.window=nil
            return
        end
        if kind=='blue'and(not weapon or weapon=='SlitheringSword')then return end
        self.sequence=self.sequence+1
        local t={id=self.sequence,kind=kind,target=w.target,weapon=weapon,generation=self.generation,window=w}
        self.selection=t;return t
    end
    function s:confirmChoice(token,accepted)
        if not token or self.selection~=token or token.generation~=self.generation then return false end
        if not accepted then
            self:settlePursuitPayment(token.window,false)
            self.selection=nil
            return false
        end
        self.window=nil
        if token.kind=='pursuit'then self.mode='pursuit';return true end
        self.selection=nil;self.charge=0;self.boundWeapon=token.weapon
        if token.kind=='red'then self.mode='red_dance';self.pending=0
        else self.mode='blue_pending';self.pending=self.cfg.bluePendingSeconds end
        return true
    end
    function s:finishPursuit(token,completed,targetValid,keepPayment)
        if self.mode~='pursuit'or self.selection~=token or token.generation~=self.generation then return false end
        local success=completed and targetValid
        local paid=self:settlePursuitPayment(token.window,success or keepPayment==true)
        if success and not paid then self.energy=math.max(0,self.energy-M.SEGMENT) end
        self.selection=nil;self.mode='purple';return true
    end
    function s:finishDance(completed)
        if self.mode~='red_dance'then return false end
        if not completed then self.charge=0;self.goldInputHeld=false end
        self.mode=completed and 'red_pending' or 'purple'
        self.pending=completed and self.cfg.pendingSeconds or 0
        self.redGoldUntil=completed and self.now+RED_GOLD_WINDOW_SECONDS or nil
        return true
    end
    local function pending(s)return s.mode=='red_pending'or s.mode=='blue_pending'end
    function s:canChargeGold()
        return self.goldRuntimeReady~=false and self.energy>=M.CAPACITY
            and (self.mode=='blue_pending'
                -- 暂停红转金路线；恢复时取消下面两行注释。
                -- or self.mode=='red_dance'
                -- or self.mode=='red_pending' and self.now<self.redGoldUntil
            )
    end
    function s:goldHeld()
        return self.goldInputHeld
    end
    local function releaseGold(self)
        if not self:canChargeGold() or self.charge<1 then return false end
        self.mode='gold';self.goldLeft=3;self.goldUntil=self.now+self.cfg.goldActiveSeconds
        self.energy=300;self.charge=0;self.pending=0;self.boundWeapon=nil;self.blueSwitchCasting=nil
        return true
    end
    function s:setGoldInput(down)
        down=down==true
        local released=self.goldInputHeld and not down
        self.goldInputHeld=down
        return released and releaseGold(self) or false
    end
    function s:setLB(down)
        down=down==true;if down==self.rawLB then return end
        if down then self.rawLB=true else self:resetStanceInput() end
    end
    function s:attack(weapon,isSwitch,eligible)
        if not eligible then return false end
        if pending(self)then
            if self:canChargeGold() and self:goldHeld() then return false end
            if isSwitch then return false end
            if self.mode=='red_pending'and weapon=='SlitheringSword'then self.mode='red_active'
            elseif self.mode=='blue_pending'and weapon==self.boundWeapon then self.mode='blue_active'
            else return false end
            self.charge=0;self.pending=0;self.blueSwitchCasting=nil;return true
        end
        return false
    end
    function s:switchWeapon(weapon)
        if self.mode=='gold'then return end
        if self.mode=='blue_pending'or self.mode=='blue_active'or self.mode=='red_active'or self.mode=='red_pending'or self.mode=='red_dance'then
            self:clearColor('weapon changed');return
        end
    end
    function s:clearColor(reason)
        self.redExecution=nil
        self.swordEquipment=nil
        self.mode='purple';self.energy=0;self.charge=0;self.pending=0
        self.goldLeft=0;self.goldUntil=nil;self.boundWeapon=nil;self.reason=reason;self.blueSwitchCasting=nil
        self.redGoldUntil=nil
        self.goldNextSpendAt=0
        self.goldInputHeld=false
    end
    function s:execution(id,keepStance)
        if not keepStance then self:interruptStance('core_execution',id) end
        if (self.mode~='purple' and self.mode~='red_active') or not id or self.executions[id] then return false end
        self.executions[id]=true
        return gainEnergy(3*self.cfg.executionRestorePercent)
    end
    function s:beginExecutionPause(token)
        if self.mode~='red_active' or not token or self.redExecution then return false end
        self.redExecution=token
        return true
    end
    function s:endExecutionPause(token)
        if not token or self.redExecution~=token then return false end
        self.redExecution=nil
        return true
    end
    function s:blueMultipliers(weapon,isSwitch)
        if weapon==self.boundWeapon and
            (self.mode=='blue_active' or self.mode=='blue_pending' and isSwitch
                and (not self:goldHeld() or self.energy<M.CAPACITY)) then
            return self.cfg.blueHealthMultiplier,self.cfg.blueShachiMultiplier
        end
    end
    function s:canBoostGold()
        return self.mode=='gold' and self.now<self.goldUntil
            and (self.goldLeft>0 or self.now<self.goldNextSpendAt)
    end
    -- Exact hit-group ID must be supplied by native execution/segment lifetime.
    -- Never infer grouping from time, damage channel, or the enemy identity.
    function s:planHit(groupId,weapon,eligible,isCounter,castId)
        if not groupId then return end
        local old=self.groups[groupId]
        if old then
            if not old.gold or self:canBoostGold() then return old end
            return
        end
        if self.groupCount>=128 then return end -- bounded, fail closed
        local g={id=groupId,generation=self.generation,hp=1,shachi=1,committed=false,eligible=eligible==true}
        if g.eligible then
            if self:canBoostGold() then
                g.gold=true;g.hp=self.cfg.goldMultiplier;g.shachi=self.cfg.goldMultiplier
            elseif(self.mode=='blue_active'or self.mode=='blue_pending')and weapon==self.boundWeapon
                and not(self.mode=='blue_pending'and self:goldHeld() and self.energy>=300)then
                g.hp=self.cfg.blueHealthMultiplier;g.shachi=self.cfg.blueShachiMultiplier
            end
            if isCounter then g.hp=g.hp*self:counterDamageMultiplier(castId)end
        end
        self.groups[groupId]=g;self.groupCount=self.groupCount+1;return g
    end
    function s:confirmHit(groupId,effective)
        local g=self.groups[groupId]
        if not g or g.generation~=self.generation or g.committed or not effective then return false end
        if g.gold and not self:canBoostGold() then return false end
        g.committed=true
        if g.gold and self.now>=self.goldNextSpendAt then
            self.goldLeft=self.goldLeft-1
            self.energy=self.goldLeft*M.SEGMENT
            self.goldNextSpendAt=self.now+GOLD_HIT_COOLDOWN
            return true,true
        end
        return true,false
    end
    function s:closeHit(groupId)
        local g=self.groups[groupId];if not g then return end
        self.groups[groupId]=nil;self.groupCount=self.groupCount-1
    end
    function s:advance(now)
        assert(type(now)=='number'and now==now and now<math.huge,'finite game time required')
        if now<self.now then self:reset('time discontinuity',self.scope);self.now=now;return end
        local dt=now-self.now
        local charging=self:canChargeGold() and self:goldHeld()
        self.now=now
        if self.window and not self.window.ultimateHeld and now>=self.window.untilTime and not self.selection then
            self:settlePursuitPayment(self.window,false)
            self.window=nil
        end
        if pending(self) or self.mode=='red_dance' then
            local idleTime=charging and 0 or dt
            if self.mode=='red_pending' and now>=self.redGoldUntil then
                self.charge=0
                if charging then idleTime=now-self.redGoldUntil end
            elseif charging then
                self.charge=math.min(1,self.charge+dt/self.cfg.goldChargeSeconds)
            else
                self.charge=math.max(0,self.charge-dt/self.cfg.goldRecedeSeconds)
            end
            if pending(self) and not self.blueSwitchCasting then
                self.pending=math.max(0,self.pending-idleTime)
                if pending(self) and self.pending==0 then
                    self.reason=self.mode=='red_pending' and 'red pending timeout' or 'blue pending timeout'
                    self.mode='purple';self.charge=0;self.boundWeapon=nil
                end
            end
        elseif self.mode=='red_active'or self.mode=='blue_active'then
            local seconds=self.mode=='red_active'and self.cfg.redDrainSeconds or self.cfg.blueDrainSeconds
            -- Advance the shared clock even while paused: no catch-up debit on end.
            local drainTime=self.mode=='red_active'and self.redExecution and 0 or dt
            self.energy=math.max(0,self.energy-300*drainTime/seconds)
            if self.energy==0 then self:clearColor('drained')end
        elseif self.mode=='gold' then
            if now>=self.goldUntil then
                self:clearColor('gold timeout')
            elseif self.goldLeft==0 and now>=self.goldNextSpendAt then
                self:clearColor('gold spent')
            end
        end
    end
    function s:buffs(weapon)
        local red=self.mode=='red_active'and weapon=='SlitheringSword'
        return {speed=weapon=='SlitheringSword'and self:attackSpeed(red and self.cfg.redSpeedMultiplier or 1)or 1,
            cost=red and self.cfg.redShachiCostMultiplier or 1,
            armor=self.protected,taken=self.protected and self.cfg.counterTakenMultiplier or 1}
    end
    s:reset('startup');return s
end
return M
