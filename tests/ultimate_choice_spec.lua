return function(U,Core,W,B,cfg,Blue)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local function setup(integrated)
        local c={now=1,scope='local',alive=true,pawn={valid=true},world={valid=true},asc={LocalAnimMontageInfo={}}}
        local state=Core.new(cfg);state:reset('test',c.scope);state:advance(c.now)
        local inputDown,paused,cancels,cues=false,false,0,0
        local a={valid=true,ActivationCount=1,bIsActive=true,
            GetClass=function()return {valid=true,path=U.class}end,GetAvatarActorFromActorInfo=function()return c.pawn end}
        local timeline={valid=true,GetFName=function()return {ToString=function()return 'Main'end}end}
        local s,window,blue
        local hooks={}
        local logs={}
        local nextConfig={valid=true,path='OtherWeapon'}
        local swordConfig={valid=true,path='/PBZCombatAsset/ActorData/Players/Hun/Weapon/SlitheringSword/Weapon_Hun_SlitheringSword.Weapon_Hun_SlitheringSword'}
        local weapons={valid=true,index=0,cooldown=0,next=1,
            GetOwner=function()return c.pawn end,
            GetCurrentChangeWeaponCooldown=function(self)return self.cooldown end,
            GetCurrentWeaponIndex=function(self)return self.index end,GetNextWeaponIndex=function(self)return self.next end,
            GetSlotWeapons=function()return 2 end,GetSlotWeapon=function(self,tag,index,data)data.WeaponConfig=index==0 and swordConfig or nextConfig;return self.present~=false end,
            SetCurrentWeapon=function(self,tag,index)
                if integrated then
                    local hook=hooks['/Script/SGameCombatSystem.CharacterWeaponsComponent:SetCurrentWeapon']
                    hook.pre(self,tag,index)
                    local accepted=not self.refuse and self.index~=index
                    if accepted then self.index=index end
                    hook.post(self,accepted,tag,index)
                    return accepted
                end
                local offer=window:offerBlueSwitch(c);self.index=index
                if offer then return window:commitBlueSwitch(c,state,offer,'OtherWeapon')end
                return false
            end}
        local inputComponent={valid=true,path='LocalInput',triggers=0,entryStarts=0}
        function inputComponent:IsHolding()return inputDown end
        function inputComponent:ForceTrigger(action)
            eq(action.path,'/SGameCombatSystem/Weapon/Input/IA_ChangeWeapon.IA_ChangeWeapon')
            eq(a.bIsActive,false)
            eq(weapons.cooldown,0)
            self.triggers=self.triggers+1
            if weapons.triggerError then error('native input trigger failed')end
            if weapons.refuse then return end
            self.entryStarts=self.entryStarts+1
            if weapons.deferSwitch then return end
            weapons:SetCurrentWeapon({TagName='Weapon.Slot.Main'},1)
            weapons.cooldown=.5;weapons.armed=true
        end
        weapons.inputComponent=inputComponent
        function c.pawn:GetComponentByClass()return weapons end
        local n={valid=function(o)return type(o)=='table'and o.valid==true end,
            path=function(o)return o.path end,object=function(o)return o end,ref=function(o)return o end,
            unwrap=function(o)return o end,text=function(o)return o end,context=function()return c end,
            resolve=function(o)return o and o.valid and o or nil end,sameRef=function(r,o)return r==o end,
            softSword=function()return weapons.index==0 end,log=function(line)logs[#logs+1]=line end,restore=function()end,
            find=function(path)
                if path=='/Script/SGameInputSystem.SGameInputComponent:ForceTrigger'then
                    return not weapons.noTrigger and {valid=true}or nil
                end
                if path=='/Script/Engine.Default__GameplayStatics'then return {valid=true,IsGamePaused=function()return paused end}end
                if path=='/Script/SGameInputSystem.Default__SGameInputUtils'then return {valid=true,GetSGameInputComponent=function()
                    return not weapons.noInput and inputComponent or nil end}end
                return {valid=true,path=path,GetFunctionFlags=function()
                    if path:find(':K2_',1,true)or path:find(':Received_ActionBegin',1,true)then return 0 end
                    return 0x400
                end}
            end}
        n.forceCancelAction=function()
            cancels=cancels+1
            if a.refuse then return false end
            a.bIsActive=false;s:ended(c,a)
            if weapons.switchOnCancel then weapons:SetCurrentWeapon({TagName='Weapon.Slot.Main'},1)end
            return true
        end
        local red={ready=true,clear=function()end,activate=function(_,context,live,token,done)
            eq(a.bIsActive,false);done('started',true);return 'pending'end}
        window=W.new(n,Core,B,cfg,{},state,red);window.blueReady=true
        s=U.new(n,state,window,function()cues=cues+1 end);window.ultimate=s
        FName=function(v)return v end
        if integrated then
            RegisterHook=function(path,pre,post)hooks[path]={pre=pre,post=post}end
            blue=Blue.new(n,window);blue:install();eq(blue.ready,true)
        end
        weapons.logs=logs
        return s,c,state,a,timeline,window,weapons,
            function(down,pause)inputDown=down;paused=pause==true end,
            function()return cancels,cues end,blue
    end
    test('LT实际成功时间线补满紫色并开放同一红蓝选择，长绝技不被一秒窗口过期',function()
        local s,c,state,a,tl,w,weapon,input,stats=setup()
        s:begin(c,a,tl);eq(state.energy,300);eq(state.mode,'purple');eq(state.window.ultimateHeld,true)
        local offer=state.window;eq(state:redOffer(c.now),offer.redChoice);eq(state:blueOffer(),offer.blueChoice)
        c.now=15;state:advance(c.now);s:update(c)
        eq(state.window,offer);eq(state.energy,300);eq(state:redOffer(c.now),offer.redChoice)
        eq(state:requestChoice('pursuit',true),nil)
        s:begin(c,a,tl);local cancels,cues=stats();eq(cues,1);eq(cancels,0)
    end)
    test('绝技结束后从真实结束时刻精确保留一秒选择，不按原技能起手时间计算',function()
        local s,c,state,a,tl=setup();s:begin(c,a,tl)
        c.now=8;a.bIsActive=false;s:ended(c,a)
        eq(state.window.untilTime,9);eq(state.window.ultimateHeld,false)
        c.now=8.999;s:update(c);eq(state:redOffer(c.now)~=nil,true)
        c.now=9;s:update(c);eq(state.window,nil);eq(s.active,nil);eq(state.energy,300)
    end)
    test('B选择先打断同一绝技再发起剑舞，确认起手后转红，迟到结束不覆盖新颜色',function()
        local s,c,state,a,tl,w,weapon,input,stats=setup();s:begin(c,a,tl)
        local offer=state.window
        eq(w:chooseRed(c,offer.redChoice,'B'),true)
        eq(a.bIsActive,false);eq(state.mode,'red_dance');eq(state.energy,300)
        s:ended(c,a);s:update(c);eq(state.mode,'red_dance');eq(state.window,nil);eq(s.active,nil)
        s:begin(c,a,tl);eq(s.active,nil)
        local cancels=stats();eq(cancels,1)
    end)
    test('切刀按键上升沿打断绝技并走原生切刀确认转蓝，长按不重复切换',function()
        local s,c,state,a,tl,w,weapon,input,stats=setup();s:begin(c,a,tl)
        input(true);c.now=1.1;s:update(c)
        eq(a.bIsActive,false);eq(weapon.index,1);eq(state.mode,'blue_pending');eq(state.energy,300)
        eq(weapon.cooldown,.5);eq(weapon.armed,true)
        eq(weapon.inputComponent.entryStarts,1);eq(weapon.inputComponent.triggers,1)
        s:update(c);eq(state.mode,'blue_pending');eq(weapon.index,1);local cancels=stats();eq(cancels,1)
        eq(weapon.inputComponent.entryStarts,1)
    end)
    test('完整原生切刀开始冷却，阻止同一次缓冲输入立即切回并清空蓝色',function()
        local s,c,state,a,tl,w,weapon,input=setup();s:begin(c,a,tl)
        input(true);c.now=1.1;s:update(c)
        -- Native Can Active Switch Attack requires cooldown <= 0. Without
        -- Change Weapon's paired cooldown the still-buffered input can pass.
        if weapon.cooldown<=0 then weapon.index=0;state:switchWeapon('SlitheringSword')end
        eq(weapon.index,1);eq(state.mode,'blue_pending');eq(state.energy,300)
    end)
    test('原生切入技可先启动再提交切刀，提交前保持紫色选择，提交后才转蓝',function()
        local s,c,state,a,tl,w,weapon,input,stats,blue=setup(true)
        weapon.deferSwitch=true;s:begin(c,a,tl);input(true);c.now=1.1;s:update(c)
        eq(weapon.inputComponent.entryStarts,1);eq(weapon.index,0)
        eq(state.mode,'purple');eq(state.energy,300);eq(weapon.cooldown,0)
        c.now=1.3;weapon:SetCurrentWeapon({TagName='Weapon.Slot.Main'},1)
        eq(state.mode,'blue_pending');eq(blue:activeState(),state)
        s:update(c);eq(weapon.inputComponent.triggers,1)
    end)
    test('取消LT时原生已完成切刀，不再重复发送切刀输入',function()
        local s,c,state,a,tl,w,weapon,input,stats,blue=setup(true)
        weapon.switchOnCancel=true
        s:begin(c,a,tl);input(true);s:update(c)
        eq(weapon.index,1);eq(state.mode,'blue_pending');eq(weapon.inputComponent.triggers,0)
    end)
    test('原生切刀输入入口未就绪时保留紫色和绝技',function()
        local s,c,state,a,tl,w,weapon,input,stats=setup();s:begin(c,a,tl);weapon.noTrigger=true
        input(true);s:update(c);eq(a.bIsActive,true);eq(weapon.index,0);eq(state.energy,300)
        local cancels=stats();eq(cancels,0)
    end)
    test('本地输入组件失效时不取消LT、不丢选择或势能',function()
        local s,c,state,a,tl,w,weapon,input,stats=setup();s:begin(c,a,tl);weapon.noInput=true
        input(true);s:update(c);eq(a.bIsActive,true);eq(weapon.index,0);eq(state.energy,300)
        eq(state:blueOffer()~=nil,true);local cancels=stats();eq(cancels,0)
    end)
    test('原生调用异常隔离于LT切刀，不冒泡清理转蓝窗口，原生稍后切刀仍能确认蓝色',function()
        local s,c,state,a,tl,w,weapon,input,stats,blue=setup(true);s:begin(c,a,tl);weapon.triggerError=true
        input(true);local ok=pcall(s.update,s,c);eq(ok,true)
        eq(a.bIsActive,false);eq(weapon.index,0);eq(state.energy,300);eq(w.armed,true)
        eq(state:blueOffer()~=nil,true)
        weapon:SetCurrentWeapon({TagName='Weapon.Slot.Main'},1)
        eq(state.mode,'blue_pending');eq(blue:activeState(),state);eq(state.energy,300)
    end)
    test('实际Blue与选择模块接线：LT原生切刀后保留蓝色300，缓冲输入不能立刻切回',function()
        local s,c,state,a,tl,w,weapon,input,stats,blue=setup(true)
        s:begin(c,a,tl);input(true);c.now=1.1;s:update(c)
        eq(a.bIsActive,false);eq(weapon.index,1);eq(state.mode,'blue_pending');eq(state.energy,300)
        eq(blue:activeState(),state);eq(w.armed,false);eq(weapon.armed,true)
        if weapon.cooldown<=0 then weapon:SetCurrentWeapon({TagName='Weapon.Slot.Main'},0)end
        c.now=1.2;s:update(c);blue:update(c)
        eq(weapon.index,1);eq(state.mode,'blue_pending');eq(state.energy,300)
        -- A subsequent real switch still cancels blue. Do not paper over a
        -- real equipment change by blindly restoring the purple balance.
        weapon.cooldown=0;weapon:SetCurrentWeapon({TagName='Weapon.Slot.Main'},0)
        eq(weapon.index,0);eq(state.mode,'purple');eq(state.energy,0)
    end)
    test('实际Blue与选择模块接线：原生切刀拒绝不转蓝不清空紫色、不强设冷却或武装',function()
        local s,c,state,a,tl,w,weapon,input,stats,blue=setup(true)
        weapon.refuse=true;s:begin(c,a,tl);input(true);s:update(c)
        eq(weapon.index,0);eq(state.mode,'purple');eq(state.energy,300)
        eq(blue:activeState(),nil);eq(weapon.cooldown,0);eq(weapon.armed,nil)
    end)
    test('LT专项日志仅前六次施放、每次十二事件封顶，不持续刷屏',function()
        local function traces(logs)
            local n=0;for _,line in ipairs(logs)do if line:match('^LT BLUE TRACE ')then n=n+1 end end;return n
        end
        local s,c,state,a,tl,w,weapon=setup()
        for activation=1,10 do
            a.ActivationCount=activation;a.bIsActive=true;c.now=activation
            s:begin(c,a,tl);a.bIsActive=false;s:ended(c,a)
        end
        eq(traces(weapon.logs),12)
        s,c,state,a,tl,w,weapon=setup();s:begin(c,a,tl);a.refuse=true
        for i=1,20 do s:interrupt(c,state.window)end
        eq(traces(weapon.logs),12);eq(state.energy,300)
    end)
    test('预先按住切刀不算新输入，暂停和冷却不取消绝技',function()
        local s,c,state,a,tl,w,weapon,input,stats=setup();input(true);s:begin(c,a,tl);s:update(c)
        eq(a.bIsActive,true);eq(weapon.index,0)
        input(false);s:update(c);input(true,true);s:update(c);eq(a.bIsActive,true)
        input(false);s:update(c);weapon.cooldown=1;input(true);s:update(c);eq(a.bIsActive,true)
        local cancels=stats();eq(cancels,0)
    end)
    test('绝技取消拒绝时不释放剑舞也不切刀，保留原选择和势能',function()
        local s,c,state,a,tl,w,weapon,input=setup();s:begin(c,a,tl);a.refuse=true
        eq(w:chooseRed(c,state.window.redChoice,'B'),false);eq(state.mode,'purple');eq(state.energy,300)
        input(true);s:update(c);eq(weapon.index,0);eq(a.bIsActive,true);eq(state.window.ultimateHeld,true)
    end)
    test('失败时间线外来角色旧代次不授权满条，死亡换世界和换代次撤销旧选择',function()
        for _,kind in ipairs({'failed','foreign','death','world','activation'})do
            local s,c,state,a,tl=setup()
            if kind=='failed'then tl.GetFName=function()return {ToString=function()return 'Failed'end}end end
            if kind=='foreign'then a.GetAvatarActorFromActorInfo=function()return {}end end
            s:begin(c,a,tl)
            if kind=='failed'or kind=='foreign'then eq(state.energy,0);eq(s.active,nil)
            else
                if kind=='death'then c.alive=false elseif kind=='world'then c.scope='other'else a.ActivationCount=2 end
                s:update(c);eq(s.active,nil);eq(state.window,nil)
            end
        end
    end)
    test('LT尾窗使用独立配置，绝技活动期间不受短尾窗限制',function()
        local s,c,state,a,tl=setup()
        local custom={};for k,v in pairs(cfg)do custom[k]=v end
        custom.ultimateChoiceSeconds=.25;custom.choiceSeconds=8;state.cfg=custom
        s:begin(c,a,tl);c.now=20;s:update(c);eq(state.window.ultimateHeld,true)
        a.bIsActive=false;s:ended(c,a);eq(state.window.untilTime,20.25)
        eq(state.window.redChoice.untilTime,20.25);eq(state.window.blueChoice.untilTime,20.25)
        c.now=20.25;s:update(c);eq(state.window,nil)
    end)
    return rows,count
end
