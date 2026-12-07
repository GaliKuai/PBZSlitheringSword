return function(W,C,B,cfg,Harness)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup(liveCore,red)
        local c={scope='world',now=1,alive=true};local a={path='Counter',address=1};local target={path='Enemy',address=2};local bullet={path='Bullet',address=3}
        local n={pursuit={},log=function()end,softSword=function()return true end,
            ref=function(o)return o and{object=o,path=o.path,address=o.address}end,sameRef=function(r,o)return r and r.object==o end,
            profile=function()return {id='Martial'},true end,validTarget=function()return true end,
            equipped=function()return true end,restore=function()end}
        n.activate=function(_,t,e,done)n.done=done;n.token=t;return 'pending'end
        n.restoreCounterFrame=function(id)n.restoredFrame=id end
        local protection={grant=function(_,context)eq(context,c);n.grants=(n.grants or 0)+1;return not n.rejectWindowProtection end}
        function protection:grantCounter(context,id,multiplier)
            eq(context,c);eq(multiplier,cfg.counterTakenMultiplier);n.protected=id
            return not n.rejectCounterProtection
        end
        function protection:endCounter(id)
            if n.protected==id then n.protected=nil end
        end
        local window=W.new(n,C,B,cfg,protection,liveCore,red)
        Harness.attach(window,W,C,B,cfg,n,protection,liveCore,red)
        return window,n,c,a,target,bullet
    end
    local function success(s,c,a,t,b)
        s:begin(c,a,1);s:perfect(c,a,1,t,b);c.now=c.now+.2;s:ended(c,a,1,false)
    end
    test('反击与追击保护失败不发布增强成功或可追击窗口',function()
        local s,n,c,a,t,b=setup();s:arm(c);n.rejectCounterProtection=true
        s:begin(c,a,1);eq(s:perfect(c,a,1,t,b),false)
        eq(s.cast.success,nil);eq(s.core.counter.success,false);eq(s.core.protected,false)
        eq(n.restoredFrame,s.cast.id)
        n.rejectCounterProtection=false;eq(s:perfect(c,a,1,t,b),true)
        n.rejectWindowProtection=true;c.now=2;s:ended(c,a,1,false)
        eq(s.core.window,nil);eq(s.core.energy,200)
    end)
    test('实战获取直接供借力打力消费，切刀和测试档保留实战余额',function()
        local live=C.new(cfg)
        local s,n,c,a,target,bullet=setup(live)
        live:reset('player',c.scope)
        for i=1,4 do live:award('guard',i) end
        eq(live.energy,100)
        s:enableLive(c);eq(s.core,live);eq(s.testTier,nil)
        success(s,c,a,target,bullet);eq(live.energy,0)
        live:award('guard','later')
        n.softSword=function()return false end
        s:update(c);eq(s.core,nil);eq(live.energy,25)
        n.softSword=function()return true end
        s:enableLive(c);eq(s.core,live)
        s:arm(c);eq(s.core.energy,200);eq(live.energy,25)
        s:arm(c);s:arm(c);eq(s.core,live);eq(live.energy,25)
    end)
    test('收招后按追击键立即扣一格，开始和完成均不重复扣费',function()
        local s,n,c,a,t,b=setup();s:arm(c);eq(s.core.energy,200)
        s:begin(c,a,1);s:perfect(c,a,1,t,b);eq(s.core.window,nil);eq(s:choose(c),false);eq(n.grants,nil)
        eq(n.protected,s.cast.id);local castId=s.cast.id
        c.now=2;s:ended(c,a,1,false);eq(s.core.window.target.object,t);eq(s.core.window.tier,2);eq(s.core.window.untilTime,2+cfg.pursuitSeconds)
        eq(n.grants,1);eq(n.protected,nil);eq(n.restoredFrame,castId)
        eq(s:choose(c),true);eq(n.token.target.object,t);eq(s.core.energy,100)
        eq(s:choose(c),false);eq(s.core.energy,100)
        n.done('started',true);eq(s.core.energy,100);n.done(true,true);eq(s.core.energy,100);eq(s.core.window,nil)
    end)
    test('收招后资格回调接收的追击输入立即扣费，执行位忙到超时可退款',function()
        local s,n,c,a,t,b=setup();s:arm(c);success(s,c,a,t,b)
        local offer=s.core.window;c.now=offer.showAt
        eq(s:choose(c,offer,true),true);eq(offer.buffered,true);eq(n.token,nil);eq(s.core.energy,100)
        c.now=offer.untilTime;s:update(c)
        eq(s.core.window,nil);eq(s.core.pursuitPayment,nil);eq(s.core.energy,200)
    end)
    test('已确认的完美三段可在原生切刀取消反击时移交转蓝',function()
        local s,n,c,a,t,b=setup()
        s.blueReady=true
        s:arm(c);s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
        local state=s.core
        local offer=s:offerBlueSwitch(c)
        eq(offer~=nil,true)
        s.switchOffer=offer
        n.softSword=function()return false end
        c.now=1.25
        eq(s:ended(c,a,1,true),true)
        eq(state.window.pursuitUnavailable,true)
        eq(s:commitBlueSwitch(c,state,{},'Other'),false)
        eq(s:commitBlueSwitch(c,state,offer,'Other'),true)
        eq(s.armed,false);eq(state.mode,'blue_pending');eq(state.energy,300)
        eq(state.boundWeapon,'Other');eq(n.protected,nil)
    end)
    test('已接受的剑花或追击及过期窗口不能转蓝',function()
        local red={ready=true,clear=function()end}
        for _,case in ipairs({'red','pursuit','expired','no_edge'}) do
            local s,n,c,a,t,b=setup(nil,red)
            s.blueReady=true
            if case=='no_edge' then n.profile=function()return nil,true end end
            s:arm(c);s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
            if case=='red' then
                eq(s:chooseRed(c,s.core:redOffer(c.now),'press'),true)
            elseif case=='pursuit' then
                c.now=s.cast.offer.showAt
                eq(s:choose(c,s.cast.offer),true)
                eq(s.core.energy,200)
            else
                c.now=c.now+.1;s:ended(c,a,1,false)
                c.now=c.now+cfg.choiceSeconds
            end
            eq(s:offerBlueSwitch(c),nil)
        end
    end)
    test('普通失败、取消、错误实例和旧施放不能开启窗口',function()
        local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1)
        eq(s:perfect(c,{},1,t,b),false);eq(s:perfect(c,a,2,t,b),false);s:ended(c,a,1,false);eq(s.core.window,nil);eq(s.core.energy,200)
        s:begin(c,a,2);s:perfect(c,a,2,t,b);s:ended(c,a,2,true);eq(s.core.window,nil);eq(s.core.energy,200);eq(n.grants,nil)
    end)
    test('三段窗口按配置超时，不消费势能；离线段位夹具关闭',function()
        local s,n,c,a,t,b=setup();s:arm(c);s:arm(c);success(s,c,a,t,b)
        eq(s.core.window.tier,3);eq(s.core.window.showAt,1.5)
        eq(s.core.window.untilTime,1.5+cfg.choiceSeconds)
        c.now=s.core.window.untilTime;s:update(c);eq(s.core.window,nil);eq(s.core.energy,300)
        eq(s:choose(c),false);s:arm(c);eq(s.armed,false)
    end)
    test('三段完美反击原生取消后，立即高亮并保留完整一秒转红窗口',function()
        local red={ready=true,clear=function()end,activate=function(_,_,state,token,done)
            eq(token.kind,'red');eq(state.energy,300);done('started',true);return 'pending'
        end}
        local s,n,c,a,t,b=setup(nil,red)
        s:arm(c);s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
        local early=s.core:redOffer(c.now)
        eq(early~=nil,true);eq(early.untilTime,nil)
        eq(s:chooseRed(c,early,'test'),true);eq(s:chooseRed(c,early,'test'),false)
        eq(s.core.mode,'purple')
        c.now=1.25;eq(s:ended(c,a,1,true),true)
        local offer=s.core.window
        eq(offer.redOnly,true);eq(offer.pursuitUnavailable,true);eq(offer.redChoice,early)
        eq(offer.showAt,c.now);eq(offer.untilTime,c.now+cfg.choiceSeconds)
        eq(s.core:redOffer(c.now),early);eq(s.core:redOffer(offer.untilTime),nil)
        eq(s:choose(c),false);eq(s.core:requestChoice('blue',true,'Other'),nil)
        eq(n.grants,nil);eq(n.protected,nil);eq(s.core.energy,300)
        n.validTarget=function()return false end
        s:update(c);eq(s:chooseRed(c,early,early.input),true)
        eq(s.core.mode,'red_dance');eq(s.core.energy,300);eq(s.core:redOffer(c.now),nil)
    end)
    test('取消时未完美、武装不合格、红色未就绪、已选追击或作用域失效均不开红窗',function()
        for _,case in ipairs({'imperfect','no_edge','unknown','not_ready','pursuit','world','death','weapon'}) do
            local s,n,c,a,t,b=setup(nil,{ready=case~='not_ready',clear=function()end})
            if case=='no_edge' or case=='unknown' then n.profile=function()return nil,case=='no_edge' end end
            s:arm(c);s:arm(c);s:begin(c,a,1)
            if case~='imperfect' then s:perfect(c,a,1,t,b) end
            if case=='pursuit' then
                local offer=s.cast.offer;c.now=offer.showAt
                eq(s:choose(c,offer),true);eq(s.core.energy,200)
            elseif case=='world' then c.scope='other'
            elseif case=='death' then c.alive=false
            elseif case=='weapon' then n.softSword=function()return false end end
            local state=s.core
            eq(s:ended(c,a,1,true),false);eq(state.window,nil);eq(state.energy,300);eq(n.grants,nil)
        end
    end)
    test('已确认无武学武装时获得补偿，资格未知只保留防反保护',function()
        for _,known in ipairs({false,true})do
            local s,n,c,a,t,b=setup();n.profile=function()return nil,known end;s:arm(c)
            s:begin(c,a,1);s:perfect(c,a,1,t,b)
            eq(s.cast.damageMultiplier,known and cfg.noEdgeCounterMultiplier or 1)
            eq(n.protected,s.cast.id)
            s:ended(c,a,1,false)
            eq(s.core.window,nil);eq(s.core.energy,known and 100 or 200);eq(n.protected,nil)
        end
    end)
    test('一段完美反击与武装无关，保护只在反击途中且结束扣一格',function()
        local s,n,c,a,t,b=setup();n.profile=function()return nil,false end
        eq(s:arm(c,true),true);eq(s.core.energy,100)
        s:begin(c,a,1);eq(s:perfect(c,a,1,t,b),true)
        eq(s.cast.damageMultiplier,1);eq(s.cast.offer,nil);eq(n.protected,s.cast.id)
        eq(s:ended(c,a,1,false),true);eq(s.core.energy,0);eq(n.protected,nil)
        eq(s:ended(c,a,1,false),false);eq(s.core.energy,0);eq(n.grants,nil)
    end)
    test('反击取消或换图回收本次格挡帧',function()
        for _,change in ipairs({false,true})do
            local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
            local castId=s.cast.id
            if change then c.scope='other';s:update(c) else s:ended(c,a,1,true) end
            eq(n.restoredFrame,castId);eq(n.protected,nil)
        end
    end)
    test('窗口内目标无效、死亡换图换刀均取消且不扣费',function()
        local s,n,c,a,t,b=setup();s:arm(c);success(s,c,a,t,b);n.validTarget=function()return false end;s:update(c)
        eq(s.core.window,nil);eq(s.core.energy,200)
        for _,kind in ipairs({'death','world','weapon'})do
            s,n,c,a,t,b=setup();s:arm(c);success(s,c,a,t,b)
            if kind=='death'then c.alive=false elseif kind=='world'then c.scope='other'else n.softSword=function()return false end end
            s:update(c);eq(s.armed,false);eq(s.core,nil)
        end
    end)
    test('施放开始冻结段位，重复完美和结束不增加收益',function()
        local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1);s.core.energy=300
        eq(s:perfect(c,a,1,t,b),true);eq(s:perfect(c,a,1,t,b),false);s:ended(c,a,1,false)
        eq(s.core.window.tier,2);eq(s:ended(c,a,1,false),false);eq(n.grants,1)
    end)
    test('反击结束时目标无效或武学武装已更换，不发保护也不扣费',function()
        for _,predicate in ipairs({'validTarget','equipped'}) do
            local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
            n[predicate]=function()return false end
            eq(s:ended(c,a,1,false),false);eq(s.core.window,nil);eq(n.grants,nil);eq(s.core.energy,200)
        end
    end)
    test('完美格挡显示同一目标的QTE，预输入在反击结束后才允许派发',function()
        local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1)
        eq(s.cast.offer,nil);eq(s:perfect(c,a,1,t,b),true)
        local offer=s.cast.offer
        eq(offer.target.object,t);eq(offer.untilTime,nil);eq(n.grants,nil)
        eq(offer.showAt,1.5);c.now=1.499;eq(s:choose(c,offer),false);c.now=1.5
        eq(s:choose(c,offer),true);eq(s:choose(c,offer),false)
        eq(n.token,nil);eq(s.core.energy,100)
        c.now=3;s:ended(c,a,1,false)
        eq(n.token,nil);eq(s.core.window,offer);eq(offer.buffered,true)
        eq(offer.untilTime,3+cfg.pursuitSeconds);eq(n.grants,1)
        eq(s:choose(c,offer),true);eq(offer.buffered,nil)
        eq(s.core.energy,100);n.done('started',true);n.done(true,true);eq(s.core.energy,100)
    end)
    test('反击取消或目标失效会丢弃预输入',function()
        for _,cancelled in ipairs({true,false}) do
            local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
            local offer=s.cast.offer;c.now=offer.showAt;eq(s:choose(c,offer),true);eq(s.core.energy,100)
            if not cancelled then n.validTarget=function()return false end end
            s:ended(c,a,1,cancelled)
            eq(s:choose(c,offer),false);eq(n.token,nil);eq(n.grants,nil);eq(s.core.energy,200)
        end
    end)
    test('确认收到追击键的同帧反击取消可接续，后续帧的外部取消仍退款',function()
        for _,elapsed in ipairs({0,.02}) do
            local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
            local offer=s.cast.offer;c.now=offer.showAt
            eq(s:choose(c,offer,true),true);eq(s.core.energy,100)
            c.now=c.now+elapsed;s:ended(c,a,1,true)
            if elapsed==0 then
                eq(s.core.window,offer);eq(s:choose(c,offer),true);eq(s.core.energy,100)
                n.done('started',true);n.done(true,true);eq(s.core.energy,100)
            else
                eq(s.core.energy,200);eq(s.core.pursuitPayment,nil);eq(n.token,nil)
            end
        end
    end)
    test('影之武装强接接受本次主动取消，异步取消无效且失败只尝试一次',function()
        for _,confirmed in ipairs({true,false}) do
            local s,n,c,a,t,b=setup();s:arm(c);s:begin(c,a,1);s:perfect(c,a,1,t,b)
            local offer=s.cast.offer;c.now=offer.showAt;eq(s:choose(c,offer),true)
            local attempts=0
            n.interruptCounter=function(context,cast,target)
                attempts=attempts+1;eq(context,c);eq(cast.ref.object,a);eq(target.object,t);eq(cast.interrupting,true)
                if confirmed then s:ended(c,a,1,true)end
                return confirmed
            end
            s:interrupt(c,offer);s:interrupt(c,offer);eq(attempts,1);eq(n.token,nil)
            if not confirmed then s:ended(c,a,1,true)end
            eq(s:choose(c,offer),confirmed)
            eq(n.grants,confirmed and 1 or nil);eq(s.core.energy,confirmed and 100 or 200)
        end
    end)
    test('追击起手前失败只返还一次，确认起手后的原生取消保留扣费',function()
        for _,outcome in ipairs({'rejected','unconfirmed','cancelled','prompt_failed'}) do
            local s,n,c,a,target,bullet=setup();s:arm(c)
            if outcome=='prompt_failed' then
                s:begin(c,a,1);s:perfect(c,a,1,target,bullet)
                local offer=s.cast.offer;c.now=offer.showAt
                eq(s:choose(c,offer),true);eq(s.core.energy,100)
                s:closePrompt();s:closePrompt()
            else
                success(s,c,a,target,bullet);c.now=s.core.window.showAt
                if outcome=='rejected' then n.activate=function()eq(s.core.energy,100);return false end end
                eq(s:choose(c),outcome~='rejected')
                if outcome~='rejected' then
                    eq(s.core.energy,100)
                    if outcome=='cancelled' then n.done('started',true) end
                    local keepPayment=outcome=='cancelled'
                    n.done(false,false,'native end',keepPayment);n.done(false,false,'native end',keepPayment)
                end
            end
            eq(s.core.energy,outcome=='cancelled' and 100 or 200);eq(s.core.pursuitPayment,nil)
        end
    end)
    test('生产窗口不暴露势能注入或测试提示接口',function()
        local clean=W.new({},C,B,cfg,{},C.new(cfg))
        eq(clean.arm,nil);eq(clean.prompt,nil)
    end)
    return rows,count
end
