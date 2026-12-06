return function(Q)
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
        local flags={down=false,paused=false,target=true,shown=true}
        local core={energy=200,window={target=target,untilTime=2}}
        local window={core=core,armed=true,scope=c.scope,choices=0}
        local n={context=function()return c end,pursuit={},log=function()end,
            valid=function(o)return type(o)=='table'and type(o.IsValid)=='function'and o:IsValid()end,
            path=function(o)return o and o.path end,object=function(o)return o end,unwrap=function(o)return o end,
            text=function(value)return value end,
            ref=function(o)return {object=o}end,resolve=function(r)return r and(r.object or r)end,
            validTarget=function()return flags.target end,
            yieldShadowArm=function()
                if flags.foreignExecution then return false end
                if flags.busy then flags.busy=false;flags.yielded=true end
                return true
            end}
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
                return (path==EXEC_CHANNEL or path:find('AbilityInputUtils:',1,true)) and 0x400 or 0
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
        n.pursuit.pending=nil;eq(h[CAN].pre(a),nil)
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
    test('资格回调收下按键，同一游戏线程回调让普通武装让步并派发',function()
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
        f.press=false;f.busy=true;q:update(c);eq(w.choices,0)
        f.scheduled();eq(f.yielded,true);eq(w.choices,1)
        eq(h[EXEC_CHANNEL].post(component,true,'ShachiWeapon'),nil)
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
    test('预览五秒不拦输入，不选择、不扣费，到期自动移除',function()
        local q,n,w,ui,c,f,h=setup();w.core.window=nil;w.armed=false
        q:preview(c);eq(q.previewWindow.untilTime,6);eq(q.visible,false);eq(w.choices,0);eq(w.core.energy,200)
        eq(next(h),nil);c.now=6;q:update(c);eq(q.previewWindow,nil);eq(n.pursuit.pending,nil)
    end)
    test('F8不替换已经打开的实战追击窗口',function()
        local q,n,w,ui,c=setup();q:update(c);local active=w.core.window
        q:preview(c);eq(q.previewWindow,nil);eq(q.visible,true);eq(w.core.window,active)
    end)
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
    test('其他原生演出拒绝交接时立刻撤销，原请求不进入轮询等待',function()
        local q,n,w,ui,c,f,h,input=setup();q:update(c)
        function w:choose(_,offer)offer.buffered=true;return true end
        h[EVENT].pre({},c.asc,input);eq(w.core.window.buffered,true)
        f.foreignExecution=true;f.scheduled();eq(w.core.window.buffered,nil)
        eq(w.rejected,'native execution did not yield');eq(w.choices,0)
    end)
    return rows,count
end
