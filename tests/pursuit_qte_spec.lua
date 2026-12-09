return function(Q,Pursuit,Cost)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local INPUT='/PBZInput/InputActions/IA_ShachiAbility.IA_ShachiAbility'
    local HOLD='/PBZInput/InputActions/IA_ShachiAbility_Hold.IA_ShachiAbility_Hold'
    local CAN='/PBZCombatAsset/Prototypes/Abilities/Base/BP_ShachiAbility_Base.BP_ShachiAbility_Base_C:K2_CanActivateAbility'
    local EVENT='/Script/SGameInputSystem.AbilityInputUtils:TryActivateAbilitiesByTagAndInput'
    local CLASS_EVENT='/Script/SGameInputSystem.AbilityInputUtils:TryActivateAbilityByClassAndInput'
    local EXEC_CAN='/SGameExecution/GA/GA_PerformExecutionBase.GA_PerformExecutionBase_C:K2_CanActivateAbility'
    local SHACHI_SELECTOR='/PBZCombatAsset/Prototypes/Abilities/GA_PerformShachiWeaponExecution.GA_PerformShachiWeaponExecution_C'
    local EXEC_CHANNEL='/Script/SGameExecution.ExecutionComponent:CanPerformExecution'
    local function setup()
        local serial=0
        local function object(path,fields)
            serial=serial+1;local address=serial;local o=fields or{}
            o.path=path;o.IsValid=function()return true end;o.GetAddress=function()return address end;return o
        end
        local pawn=object('Player');local asc=object('ASC');local input=object(INPUT);local held=object(HOLD);local target=object('Enemy')
        local c={pawn=pawn,asc=asc,scope='world',now=1,alive=true}
        local flags={down=false,paused=false,target=true,shown=true,inputStamp=100}
        c.pc=object('Controller',{PlayerInput=object('PlayerInput',{ActionInstanceData={
            Contains=function(_,action)eq(action,input);return flags.inputStamp~=nil end,
            Find=function(_,action)eq(action,input);return {LastTriggeredWorldTime=flags.inputStamp}end,
        }})})
        local core={energy=200,window={target=target,untilTime=2}}
        local window={core=core,armed=true,scope=c.scope,choices=0}
        local n={context=function()return c end,pursuit={},log=function()end,
            valid=function(o)return type(o)=='table'and type(o.IsValid)=='function'and o:IsValid()end,
            path=function(o)return o and o.path end,object=function(o)return o end,unwrap=function(o)return o end,
            text=function(value)return value end,
            ref=function(o)return {object=o}end,resolve=function(r)return r and(r.object or r)end,
            validTarget=function()return flags.target end}
        local component=object('Input',{IsHolding=function(_,action)
            if action==input then return flags.press==true end
            eq(action,held);return flags.down
        end})
        local lib=object('InputLib',{GetSGameInputComponent=function(_,actor)eq(actor,pawn);return component end})
        local game=object('Gameplay',{IsGamePaused=function()return flags.paused end})
        n.find=function(path)
            if path==INPUT then return input end
            if path==HOLD then return held end
            if path=='/Script/SGameInputSystem.Default__SGameInputUtils'then return lib end
            if path=='/Script/Engine.Default__GameplayStatics'then return game end
            return object(path,{GetFunctionFlags=function()
                return (path==EXEC_CHANNEL or path:find('AbilityInputUtils:',1,true)
                    or path=='/Script/SGameAttributes.AttributeUtils:ModifyCharacterAttributeValue') and 0x400 or 0
            end})
        end
        local ui={removals=0,updates=0,remove=function(self)self.removals=self.removals+1 end,
            update=function(self,_,_,action)eq(action,input);self.updates=self.updates+1;return flags.shown end}
        window.choose=function(self,context)
            eq(context,c);self.choices=self.choices+1;self.core.selection={};n.pursuit.pending={};return true
        end
        function window:closePrompt() self.core.window=nil end
        function window:rejectPursuit(offer,reason) self.rejected=reason;offer.buffered=nil end
        local hooks={}
        RegisterHook=function(path,pre,post)hooks[path]={pre=pre,post=post};return 1,2 end
        local q=Q.new(n,window,ui,function(callback)flags.scheduled=callback end)
        local ability=object('OrdinaryShadowArm',{GetAvatarActorFromActorInfo=function()return pawn end})
        return q,n,window,ui,c,flags,hooks,input,ability,object
    end
    test('影之武装原生事件选择一次，只拦本地普通武装技',function()
        local q,n,w,ui,c,f,h,input,a,obj=setup();q:update(c);eq(q.visible,true)
        local selector=obj('ExecutionSelector',{GetClass=function()return obj('Execution')end})
        eq(h[EXEC_CAN].pre(selector,{AvatarActor=c.pawn}),nil)
        selector.GetClass=function()return obj(SHACHI_SELECTOR)end
        selector.Channel={} -- UE4SS may expose the inherited Blueprint field as TrivialObject.
        eq(h[EXEC_CAN].pre(selector,{AvatarActor=c.pawn}),false)
        eq(h[CAN].pre(a,{AvatarActor=obj('OtherPlayer')}),nil)
        local cdo=obj('Default__OrdinaryShadowArm',{GetAvatarActorFromActorInfo=function()return nil end})
        eq(h[CAN].pre(cdo,{AvatarActor=c.pawn}),false)
        eq(h[CAN].pre(a),false)
        h[EVENT].pre({},c.asc,input);eq(w.choices,1);eq(w.core.energy,200);eq(q.visible,false)
        h[EVENT].pre({},c.asc,input);eq(w.choices,1)
        eq(h[CAN].pre(a),false)
        n.pursuit.pending=nil;eq(h[CAN].pre(a),false)
    end)
    test('武装资格检查当帧收到短按，先选追击且重复原生分发只处理一次',function()
        local q,n,w,ui,c,f,h,input,a,obj=setup();q:update(c)
        local selector=obj('ShadowArmExecutionSelector',{Channel={},GetClass=function()return obj(SHACHI_SELECTOR)end})
        eq(h[EXEC_CAN].pre(selector,{AvatarActor=c.pawn}),false);eq(w.choices,0)
        f.press=true
        eq(h[EXEC_CAN].pre(selector,{AvatarActor=c.pawn}),false);eq(w.choices,1);eq(q.visible,false)
        f.press=false
        h[CLASS_EVENT].pre({},c.asc,input);eq(w.choices,1)
    end)
    test('按类分发的武装输入与按标签重复分发只处理一次',function()
        local q,n,w,ui,c,f,h,input=setup();q:update(c)
        h[CLASS_EVENT].pre({},c.asc,input);eq(w.choices,1)
        h[EVENT].pre({},c.asc,input);eq(w.choices,1)
    end)
    test('资格回调收下按键，单次游戏线程回调派发',function()
        local q,n,w,ui,c,f,h,_,a,obj=setup();q:update(c)
        local component=obj('ExecutionComponent',{GetOwner=function()return c.pawn end})
        local offer=w.core.window
        local dispatch=w.choose
        function w:choose(context,chosen,receivedInput)
            eq(chosen,offer)
            if receivedInput then chosen.buffered=true;return true end
            chosen.buffered=nil
            return dispatch(self,context)
        end
        f.press=true
        eq(h[CAN].pre(a,{AvatarActor=c.pawn}),false)
        eq(w.choices,0);eq(offer.buffered,true)
        eq(h[EXEC_CHANNEL].post(component,true,'ShachiWeapon'),false)
        eq(h[EXEC_CHANNEL].post(component,true,'Execution'),nil)
        f.press=false;q:update(c);eq(w.choices,0)
        f.scheduled();eq(w.choices,1)
        eq(h[EXEC_CHANNEL].post(component,true,'ShachiWeapon'),false)
        q:update(c);eq(w.choices,1)
    end)
    test('已按住追击键不自动选，必须松开后重新点按',function()
        local q,n,w,ui,c,f,h,input=setup();f.down=true;q:update(c);q:update(c)
        h[EVENT].pre({},c.asc,input);eq(w.choices,0)
        f.down=false;q:update(c);f.down=true;q:update(c);eq(w.choices,1)
        q:update(c);eq(w.choices,1)
    end)
    test('其他输入、其他玩家和隐藏QTE不选择',function()
        local q,n,w,ui,c,f,h,input,a,obj=setup();q:update(c)
        h[EVENT].pre({},obj('ForeignASC'),input)
        h[EVENT].pre({},c.asc,obj('/PBZInput/InputActions/IA_Execution.IA_Execution'));eq(w.choices,0)
        f.shown=false;q:update(c);h[EVENT].pre({},c.asc,input);eq(w.choices,0);eq(h[CAN].pre(a),nil)
    end)
    test('窗口超时或目标失效不追击不扣费，输入恢复原生处理',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c);c.now=2;q:update(c)
        h[EVENT].pre({},c.asc,input);eq(w.choices,0);eq(w.core.energy,200);eq(h[CAN].pre(a),nil)
        c.now=1;f.target=false;q:update(c);eq(q.visible,false);eq(w.choices,0)
    end)
    test('暂停和换世界关闭QTE，不把旧窗口带给新玩家',function()
        local q,n,w,ui,c,f,h,input=setup();q:update(c);f.paused=true;q:update(c)
        h[EVENT].pre({},c.asc,input);eq(w.choices,0);eq(q.visible,false)
        f.paused=false;c.scope='new world';q:update(c);eq(q.visible,false);eq(w.choices,0)
    end)
    test('UI故障取消未选窗口，保留全部势能与其他原生技能',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c);q:fail(c,'fixture UI failure')
        eq(w.core.window,nil);eq(w.core.energy,200);eq(q.visible,false)
        eq(h[CAN].pre(a),nil);h[EVENT].pre({},c.asc,input);eq(w.choices,0)
    end)
    test('生产适配器不再暴露预览入口',function()local q=setup();eq(q.preview,nil)end)
    test('早亮提示接收一次武装输入，原生同帧收招后交给追击',function()
        local q,n,w,ui,c,f,h,input,a=setup()
        local offer=w.core.window;w.core.window=nil;offer.untilTime=nil;offer.showAt=1.5
        w.cast={offer=offer}
        local dispatch=w.choose
        function w:choose(context,chosen,receivedInput)
            eq(chosen,offer)
            eq(receivedInput,self.cast~=nil)
            if self.cast then chosen.buffered=true;return true end
            eq(chosen.buffered,true);chosen.buffered=nil
            return dispatch(self,context)
        end
        q:update(c);eq(q.visible,false);eq(ui.updates,0)
        c.now=1.5;q:update(c);eq(q.visible,true)
        h[CLASS_EVENT].pre({},c.asc,input);eq(offer.buffered,true);eq(q.visible,false)
        eq(h[CAN].pre(a),false)
        q:update(c);eq(w.choices,0)
        h[EVENT].pre({},c.asc,input);eq(w.choices,0)
        w.cast=nil;w.core.window=offer;offer.untilTime=2
        f.scheduled();eq(w.choices,1);eq(w.core.energy,200)
        q:update(c);eq(w.choices,1)
    end)
    test('原生中止确认后同一轮接追击，并重新读取本地角色时间',function()
        local q,n,w,ui,c,f,h,input=setup()
        local offer=w.core.window;offer.untilTime=nil;w.core.window=nil;w.cast={offer=offer}
        local dispatch=w.choose
        function w:choose(context,chosen)
            eq(chosen,offer)
            if self.cast then chosen.buffered=true;return true end
            eq(context.now,1.1);chosen.buffered=nil;return dispatch(self,context)
        end
        function w:interrupt(context,chosen)
            eq(context.now,1);self.cast=nil;self.core.window=chosen
            chosen.untilTime=2;c.now=1.1
        end
        q:update(c);h[EVENT].pre({},c.asc,input);eq(w.choices,0)
        f.scheduled();eq(w.choices,1);eq(w.core.energy,200)
    end)
    test('本次反击没有移交到追击窗口时立刻撤销',function()
        local q,n,w,ui,c,f,h,input=setup();q:update(c)
        local offer=w.core.window
        w.cast={offer=offer};w.core.window=nil;offer.untilTime=nil
        function w:choose(_,chosen)chosen.buffered=true;return true end
        function w:interrupt()end
        h[EVENT].pre({},c.asc,input);eq(offer.buffered,true)
        f.scheduled();eq(offer.buffered,nil)
        eq(w.rejected,'counter did not hand off the pursuit');eq(w.choices,0)
    end)
    test('点按追击松手后，正常或取消结束仍拦旧输入，下一次真按立即恢复',function()
        for _,cancelled in ipairs({false,true})do
            local q,n,w,ui,c,f,h,input,a,obj=setup()
            n.release=function()end
            n.sameRef=function(ref,object)return n.resolve(ref)==object end
            n.completed=function()return true end
            n.pursuit=Pursuit.new(n)
            local ec=obj('ExecutionComponent',{GetOwner=function()return c.pawn end})
            local selector=obj('Selector',{GetClass=function()return obj(SHACHI_SELECTOR)end})
            q:update(c);f.press=true
            eq(h[CAN].pre(a,{AvatarActor=c.pawn}),false);eq(w.choices,1)
            f.press=false;c.now=1.1;q:update(c)
            local pending=n.pursuit.pending
            pending.scope=c.scope;pending.started=true;pending.ability=n.ref(a);pending.activation=7
            local completed
            pending.done=function(result)completed=result end
            eq(n.pursuit:ended(c,a,{activation=7},cancelled),true)
            eq(completed,not cancelled);eq(n.pursuit.pending,nil)
            w.armed=false;w.core=nil
            c.now=4;q:update(c)
            for _=1,5 do
                eq(h[CAN].pre(a,{AvatarActor=c.pawn}),false)
                eq(h[EXEC_CAN].pre(selector,{AvatarActor=c.pawn}),false)
                eq(h[EXEC_CHANNEL].post(ec,true,'ShachiWeapon'),false)
            end
            eq(h[EXEC_CHANNEL].post(ec,true,'Execution'),nil)
            eq(h[CAN].pre(a,{AvatarActor=obj('Foreign')}),nil)
            eq(w.choices,1)
            f.press=true;f.inputStamp=101
            eq(h[CAN].pre(a,{AvatarActor=c.pawn}),nil)
            eq(h[EXEC_CAN].pre(selector,{AvatarActor=c.pawn}),nil)
            eq(h[EXEC_CHANNEL].post(ec,true,'ShachiWeapon'),nil)
            eq(w.choices,1)
        end
    end)
    test('持续按住原追击键不解锁，松开后新按压恢复原生武装',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        f.press=true;h[EVENT].pre({},c.asc,input)
        n.pursuit.pending=nil
        for i=1,8 do
            c.now=1+i*.1;f.inputStamp=100+i
            q:update(c);eq(h[CAN].pre(a),false)
        end
        f.press=false;c.now=2;q:update(c);eq(h[CAN].pre(a),false)
        f.press=true;eq(h[CAN].pre(a),false)
        f.press=true;f.inputStamp=110;eq(h[CAN].pre(a),nil)
    end)
    test('同一输入时间戳的缓冲重复分发不视作新按压',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        f.press=true;h[EVENT].pre({},c.asc,input)
        f.press=false;c.now=1.1;q:update(c);n.pursuit.pending=nil
        f.press=true;h[CLASS_EVENT].pre({},c.asc,input)
        eq(h[CAN].pre(a),false);eq(w.choices,1)
        f.inputStamp=101;h[CLASS_EVENT].pre({},c.asc,input)
        eq(h[CAN].pre(a),nil);eq(w.choices,1)
    end)
    test('新的点按即使在追击未结束时完成，原生结束后保留该次主动输入',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        f.press=true;h[EVENT].pre({},c.asc,input)
        f.press=false;c.now=1.1;q:update(c)
        f.press=true;f.inputStamp=101;h[CLASS_EVENT].pre({},c.asc,input)
        eq(h[CAN].pre(a),false)
        f.press=false;c.now=1.2;q:update(c);n.pursuit.pending=nil
        eq(h[CAN].pre(a),nil);eq(w.choices,1)
    end)
    test('死亡、换图、倒退时钟与失效组件清理旧输入归属',function()
        for _,reason in ipairs({'dead','scope','clock','component'})do
            local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
            f.press=true;h[EVENT].pre({},c.asc,input);n.pursuit.pending=nil
            if reason=='dead'then c.alive=false
            elseif reason=='scope'then c.scope='other';w.scope='other'
            elseif reason=='clock'then c.now=.5
            else n.resolve=function()return nil end end
            q:update(c);eq(h[CAN].pre(a),nil)
        end
    end)
    test('没有ActionInstanceData时仍按松开和重新按下恢复资格',function()
        local q,n,w,ui,c,f,h,input,a=setup();c.pc=nil;q:update(c)
        f.press=true;h[EVENT].pre({},c.asc,input)
        f.press=false;c.now=1.1;q:update(c);n.pursuit.pending=nil
        eq(h[CAN].pre(a),false)
        f.press=true;eq(h[CAN].pre(a),nil)
    end)
    test('追击选择拒绝不保留输入归属，普通武装技可以继续处理',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        function w:choose()return false end
        f.press=true;h[EVENT].pre({},c.asc,input)
        eq(q.inputClaim,nil);eq(n.pursuit.pending,nil)
        w.core.window=nil;q:update(c)
        eq(h[CAN].pre(a),nil)
    end)
    test('新按键可再次选择新追击窗口，新的归属不复用上一条输入',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        f.press=true;h[EVENT].pre({},c.asc,input)
        f.press=false;c.now=1.1;q:update(c);n.pursuit.pending=nil
        w.core.selection=nil;w.core.window={target=w.core.window.target,untilTime=3}
        q:update(c);f.press=true;f.inputStamp=101
        h[CLASS_EVENT].pre({},c.asc,input)
        eq(w.choices,2);eq(q.inputClaim.stamp,101)
        n.pursuit.pending=nil
        eq(h[CAN].pre(a),false)
    end)
    test('第二次短按已经松手才进入原生分发，仍凭新的输入时间戳放行',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        f.press=true;h[EVENT].pre({},c.asc,input)
        f.press=false;c.now=1.1;q:update(c);n.pursuit.pending=nil
        h[CLASS_EVENT].pre({},c.asc,input);eq(h[CAN].pre(a),false)
        f.inputStamp=101
        h[CLASS_EVENT].pre({},c.asc,input);eq(h[CAN].pre(a),nil)
        eq(w.choices,1)
    end)
    test('同帧的原追击输入未确认松手前，重复分发继续被拦',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        h[EVENT].pre({},c.asc,input);n.pursuit.pending=nil
        f.press=true
        h[CLASS_EVENT].pre({},c.asc,input);eq(h[CAN].pre(a),false)
        eq(w.choices,1)
    end)
    test('接受追击按键当帧先开启0.3秒免暗源，覆盖原生普通武装抢先扣费',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        local costHook
        n.unwrap=function(o)if type(o)=='table' and o.get then return o:get()end;return o end
        n.sameRef=function(ref,o)return n.resolve(ref)==o end
        RegisterHook=function(_,pre)costHook=pre end
        n.pursuitCost=Cost.new(n);n.pursuitCost:install()
        local choose=w.choose
        local delta={value=-1,get=function(self)return self.value end,set=function(self,v)self.value=v end}
        function w:choose(context)
            costHook(nil,c.pawn,{AttributeName='SpiritShadow'},0,delta)
            eq(delta.value,0)
            return choose(self,context)
        end
        f.press=true;h[EVENT].pre({},c.asc,input)
        eq(n.pursuitCost.lease.startedAt,c.now)
        eq(n.pursuitCost.lease.untilTime,c.now+.3);eq(w.choices,1)
        c.now=c.now+.3001;delta.value=-1
        costHook(nil,c.pawn,{AttributeName='SpiritShadow'},0,delta);eq(delta.value,-1)
    end)
    test('追击拒绝撤销0.3秒费用窗口，钩子未就绪时不领取选择',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c)
        n.pursuitCost=Cost.new(n)
        function w:choose()return false end
        f.press=true;h[EVENT].pre({},c.asc,input);eq(n.pursuitCost.lease,nil);eq(w.choices,0)
        n.pursuitCost:install();q.down=false;q.visible=true;q.window=w.core.window
        h[EVENT].pre({},c.asc,input);eq(n.pursuitCost.lease,nil)
    end)
    return rows,count
end
