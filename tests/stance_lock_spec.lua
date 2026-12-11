return function(Stance,Core,cfg)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local SWORD='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
    local NORMAL='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword.GA_Hun_AdvancedDash_SlitheringSword_C'
    local FLOWER='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/Attack/GA_Hun_SlitheringSword_DA.GA_Hun_SlitheringSword_DA_C'
    local B='/PBZInput/InputActions/IA_Execution.IA_Execution'
    local DODGE='/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge'
    local GUARD='/PBZDeflectSystem/Input/IA_Deflect.IA_Deflect'
    local HOLD='CharacterState.AbilityState.Stance.HoldingStanceKey'
    local function setup()
        local function obj(name,t)local o=t or{};o.name=name;return o end
        local hooks,queue,tags,inputs,instances,logs={},{},{['CharacterState.Space.Ground']=1},{},{},{}
        local s
        for _,path in ipairs({B,DODGE,GUARD})do inputs[path]=obj(path);instances[inputs[path]]={LastTriggeredWorldTime=0,TriggerEvent=0,ElapsedTriggeredTime=0}end
        local c={scope='world',alive=true,now=1}
        c.world=obj('world');c.asc=obj('asc',{LocalAnimMontageInfo={}})
        local movement=obj('move',{v={X=0,Y=0},GetCurrentMoveInputRaw=function(self)return self.v end})
        local execution=obj('execution',{CanPerformExecution=function(_,channel)eq(channel=='Execution'or channel=='ShachiWeapon',true);return c.qte==channel end})
        local component=obj('input component',{AbilitySystem=c.asc})
        function component:IsHolding(action)c.holdingReads=(c.holdingReads or 0)+1;return c.physical and c.physical[action.name]==true or false end
        c.pawn=obj('pawn',{GetLocomotionDriverComponent=function()return movement end,
            GetComponentByClass=function(_,cls)return cls.name:find('ExecutionComponent',1,true)and execution or component end})
        c.pc={IsMoveInputIgnored=function()return c.ignored==true end,
            PlayerInput=obj('player input',{ActionInstanceData={Contains=function(_,a)return instances[a]~=nil end,Find=function(_,a)return instances[a]end}})}
        function c.asc:GetGameplayTagCount(t)return tags[t.TagName]or 0 end
        local stance=obj('stance',{bIsActive=false,ActivationCount=1,['Stance Key Down']=false,
            GetClass=function()return obj(SWORD)end,GetAvatarActorFromActorInfo=function()return c.pawn end})
        stance['Go To Stance Or End']=function(a,enter,exit)eq(enter,false);a.exited=exit;a.bIsActive=false end
        local passive=obj('passive',{['Perfect Window']=0,GetAvatarActorFromActorInfo=function()return c.pawn end})
        passive['On Stance Key Release']=function(a)
            a['Stance Key Down']=false;tags[HOLD]=0
            if not s or not s.syntheticGuard then c.physical=c.physical or{};c.physical[GUARD]=false end
            hooks['On Stance Key Release'](a)
            c.nativeReleases=(c.nativeReleases or 0)+1
        end
        passive['On Stance Key Down']=function(a)
            a['Stance Key Down']=true;tags[HOLD]=1
            if not s or not s.syntheticGuard then c.physical=c.physical or{};c.physical[GUARD]=true end
            hooks['On Stance Key Down'](a)
            c.nativePresses=(c.nativePresses or 0)+1
            if c.nativePressActivates then c.asc:TryActivateAbilityByClass(obj(SWORD),false)end
        end
        local ability=obj('native dodge',{bIsActive=false,ActivationCount=1,GetClass=function()return obj(NORMAL)end,
            GetAvatarActorFromActorInfo=function()return c.pawn end})
        local n={valid=function(o)return type(o)=='table'and o.name~=nil and not o.invalid end,
            object=function(o)return o end,unwrap=function(o)return o end,ref=function(o)return o end,
            resolve=function(o)return o and not o.invalid and o or nil end,sameRef=function(a,b)return a==b end,
            path=function(o)return o.name end,text=function(x)return x end,context=function()c.contextReads=(c.contextReads or 0)+1;return c end,
            softSword=function()return not c.otherWeapon end,log=function(x)logs[#logs+1]=x end}
        local game={IsGamePaused=function()return c.paused==true end}
        n.find=function(path)
            if path=='/Script/Engine.Default__GameplayStatics'then return game end
            if path=='/Script/SGameInputSystem.Default__SGameInputUtils'then
                return obj(path,{GetSGameInputComponent=function()return component end})
            end
            if path:find('/IA_',1,true)then return inputs[path]end
            return obj(path,{GetFunctionFlags=function()return path:find('/Script/',1,true)==1 and 0x400 or 0 end})
        end
        n.forceCancelAction=function(_,a)
            if c.cancelRejected then return false end
            a.bIsActive=false;hooks['K2_OnEndAbility'](a);return true
        end
        function c.asc:TryActivateAbilityByClass(cls,remote)
            eq(cls.name,SWORD);eq(remote,false);self.resumes=(self.resumes or 0)+1
            if c.rejectResume then return false end
            if hooks.K2_CanActivateAbility and hooks.K2_CanActivateAbility(stance,{AvatarActor=c.pawn})==false then return false end
            -- Model the actual activation branch: query the pure BP function
            -- before K2_ActivateAbility's post-hook, then play enter or loop.
            local playEnter=true
            if hooks['Play Stance Enter on Activate']then
                local result=hooks['Play Stance Enter on Activate'](stance)
                if result~=nil then playEnter=result end
            end
            if playEnter then c.enters=(c.enters or 0)+1 else c.loops=(c.loops or 0)+1 end
            stance['Stance Key Down']=tags[HOLD]==1
            stance.bIsActive=true;hooks.K2_ActivateAbility(stance);return true
        end
        FName=function(x)return x end
        ExecuteInGameThread=function(fn)queue[#queue+1]=fn end
        RegisterHook=function(path,callback)
            local key=path:match(':([^:]+)$')
            if path:find('BP_ActionAbilityBase',1,true)then key='FlowerCan' end
            if path:find('BP_PlayerDodge_Base',1,true)then key='DodgeCan' end
            hooks[key]=callback
        end
        local core=Core.new(cfg);local guards={}
        s=Stance.new(n,core,function(_,down)guards[#guards+1]=down end)
        s.nativeDodge={ready=true,isOrdinary=function(_,a)return a==ability end,
            preload=function()c.preloads=(c.preloads or 0)+1 end,
            update=function()end}
        s.selectionBusy=function()return c.choice==true end
        eq(s:install(),true);s:trackScope(c)
        function component:ForceActivateExternalActionAbilityByClass(cls,action,priority)
            eq(cls.name,NORMAL);eq(action,inputs[DODGE]);eq(priority,-1)
            eq(stance.bIsActive,false);self.attempts=(self.attempts or 0)+1
            eq(tags[HOLD]or 0,0)
            if c.rejectDodge then return false end
            ability.bIsActive=true;ability.ActivationCount=ability.ActivationCount+1;s:dodgeStarted(ability);return true
        end
        local function flush()local q=queue;queue={};for _,fn in ipairs(q)do fn()end end
        local function press(path,elapsed)
            c.now=c.now+.1
            local i=instances[inputs[path]];i.LastTriggeredWorldTime=c.now+(c.inputClockOffset or 0);i.TriggerEvent=1;i.ElapsedTriggeredTime=elapsed or .016
            hooks.TryActivateAbilitiesByTagAndInput(nil,c.asc,inputs[path])
        end
        local function toggle()press(B);flush();s:update(c)end
        return s,core,c,hooks,stance,passive,ability,press,flush,toggle,tags,movement,logs,guards,instances,inputs
    end
    test('姿态补位仅授权同次活动闪身，松手攻击演出受击与换世界不续持',function()
        for _,kind in ipairs({'normal','release','attack','sequence','hit','qte','scope','generation','ended'})do
            local s,core,c,h,a,p,d,press,flush,toggle,tags=setup()
            if kind=='release'then p['On Stance Key Down'](p);a.bIsActive=true;h.K2_ActivateAbility(a)else toggle()end
            press(DODGE);flush();local generation=d.ActivationCount
            eq(s:canHoldDodgePose(c,d,generation),true)
            if kind=='release'then p['On Stance Key Release'](p)
            elseif kind=='attack'then h.TryActivateAbilitiesByTagAndInput(nil,c.asc,{name='/PBZInput/InputActions/IA_AttackL_Press.IA_AttackL_Press'})
            elseif kind=='sequence'then tags['CharacterState.Native.Sequence']=1
            elseif kind=='hit'then tags['CharacterState.Hitreact.Phase.Act']=1
            elseif kind=='qte'then c.choice=true
            elseif kind=='scope'then c.scope='new'
            elseif kind=='generation'then d.ActivationCount=generation+1
            elseif kind=='ended'then d.bIsActive=false end
            eq(s:canHoldDodgePose(c,d,generation),kind=='normal')
        end
    end)
    test('B点按常驻开关，长按和旧印记不重复切换，不依赖LB长按',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup()
        h['On Stance Key Down'](p);c.now=2;s:update(c);eq(core.locked,false)
        toggle();eq(core.locked,true);eq(a.bIsActive,true)
        h['On Stance Key Release'](p);s:update(c);eq(core.locked,true);eq(a['Stance Key Down'],true)
        s:pollDodge(c);flush();eq(core.locked,true)
        press(B,.15);flush();eq(core.locked,true)
        toggle();eq(core.locked,false);eq(a.exited,true)
    end)
    test('取消续接不遗失持键归还，攻击活动时不抢动作，拒绝攻击和持续移动可归还',function()
        for _,kind in ipairs({'attack','rejected','moving','native_down','released','scope','invalid'})do
            local s,core,c,h,a,p,d,press,flush,toggle,tags,m=setup()
            p['On Stance Key Down'](p);a.bIsActive=true;h.K2_ActivateAbility(a)
            press(DODGE);flush();eq(tags[HOLD],0);eq(c.physical[GUARD],true)
            h.TryActivateAbilitiesByTagAndInput(nil,c.asc,{name='/PBZInput/InputActions/IA_AttackL_Press.IA_AttackL_Press'})
            eq(s.guardHandoff~=nil,true)
            local attack={name='attack',bIsActive=true,GetAvatarActorFromActorInfo=function()return c.pawn end}
            if kind=='attack'then c.asc.LocalAnimMontageInfo.AnimatingAbility=attack
            elseif kind=='moving'then m.v.X=1
            elseif kind=='native_down'then p['On Stance Key Down'](p)
            elseif kind=='released'then p['On Stance Key Release'](p)
            elseif kind=='scope'then c.scope='new'
            elseif kind=='invalid'then p.invalid=true end
            d.bIsActive=false;c.now=c.now+.5;s:update(c)
            if kind=='attack'then
                eq(tags[HOLD],0);eq(s.guardHandoff~=nil,true)
                attack.bIsActive=false;c.now=c.now+.2;s:update(c)
            end
            eq(tags[HOLD],(kind=='released'or kind=='scope'or kind=='invalid')and 0 or 1)
            eq(s.guardHandoff,nil);eq(core.locked,false)
        end
    end)
    test('原版长按架势不生成B锁定，不接管原格挡，松手结束后不续接',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup()
        h['On Stance Key Down'](p)
        a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
        c.now=c.now+2;s:update(c)
        eq(core.locked,false);eq(core.rawLB,true);eq(a['Stance Key Down'],true)
        eq(h['Can Activate Ability On Frame'](p),nil);eq(h['Try Get Result Data'](a),nil)
        h['On Stance Key Release'](p)
        a['Stance Key Down']=false;h['On Stance Key Up'](a)
        eq(core.rawLB,false);eq(a['Stance Key Down'],false)
        a.bIsActive=false;h.K2_OnEndAbility(a)
        c.now=c.now+1;s:update(c)
        eq(core.locked,false);eq(c.asc.resumes,nil);eq(s.nextResume,nil)
    end)
    test('长按原版架势可用B锁定，再按B解除时交回仍按住的防御键，松手不重锁',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup()
        h['On Stance Key Down'](p)
        a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
        toggle();eq(core.locked,true);eq(a.bIsActive,true)
        toggle();eq(core.locked,false);eq(core.rawLB,true)
        eq(a.bIsActive,true);eq(a['Stance Key Down'],true);eq(a.exited,nil)
        eq(h['Can Activate Ability On Frame'](p),nil);eq(h['Try Get Result Data'](a),nil)
        h['On Stance Key Release'](p)
        a['Stance Key Down']=false;h['On Stance Key Up'](a)
        a.bIsActive=false;h.K2_OnEndAbility(a);c.now=c.now+1;s:update(c)
        eq(core.locked,false);eq(core.rawLB,false);eq(c.asc.resumes,nil)
    end)
    test('演出暂停处决两频道QTE与转红选择都保留B原逻辑，结束后旧按键不补触发',function()
        for _,kind in ipairs({'paused','ignored','Execution','ShachiWeapon','choice','sequence'})do
            local s,core,c,h,a,p,d,press,flush,toggle,tags=setup()
            if kind=='Execution'or kind=='ShachiWeapon'then c.qte=kind
            elseif kind=='sequence'then tags['CharacterState.Native.Sequence']=1 else c[kind]=true end
            press(B);flush();eq(core.locked,false)
            c.paused=false;c.ignored=false;c.qte=nil;c.choice=false;tags['CharacterState.Native.Sequence']=0
            s:pollDodge(c);flush();eq(core.locked,false)
            toggle();eq(core.locked,true)
        end
    end)
    test('B只在可接管时拒绝剑花资格，其他武器/普通QTE保持原结果',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup()
        local flower={name='flower',GetClass=function()return{name=FLOWER}end,GetAvatarActorFromActorInfo=function()return c.pawn end}
        press(B);eq(h.FlowerCan(flower),false);flush();eq(core.locked,true)
        c.qte='Execution';eq(h.FlowerCan(flower),nil)
        c.qte=nil;c.otherWeapon=true;eq(s:canToggle(c),false)
    end)
    test('无点按窗口禁用被动和架势自动格挡，精防窗口内保留原判定且不延长',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup();toggle()
        h['On Stance Key Down'](p)
        eq(h['Can Activate Ability On Frame'](p),false);eq(h['Try Get Result Data'](a),false)
        p['Perfect Window']=c.now+.12;h['Give Perfect Window'](p)
        eq(h['Can Activate Ability On Frame'](p),nil);eq(h['Try Get Result Data'](a),nil)
        local deadline=p['Perfect Window'];c.now=deadline
        eq(h['Can Activate Ability On Frame'](p),false);eq(h['Try Get Result Data'](a),false);eq(p['Perfect Window'],deadline)
        s:unlock('B_toggle',true,true);eq(h['Can Activate Ability On Frame'](p),nil)
    end)
    test('格挡保留架势及充金物理输入，闪避先交出架势后走原生普通能力再恢复',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards=setup();toggle()
        press(GUARD);h['On Stance Key Down'](p);eq(core.locked,true);eq(guards[1],true)
        h['On Stance Key Release'](p);eq(guards[2],false)
        press('/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge');flush();eq(c.preloads,1);eq(core.locked,true);eq(d.bIsActive,true)
        s:update(c);eq(a.bIsActive,false)
        d.bIsActive=false;c.now=c.now+.2;s:update(c);c.now=c.now+.11;s:update(c)
        eq(a.bIsActive,true);eq(core.locked,true)
    end)
    test('取消被拒不发动普通闪避且架势不退出，原生拒绝后恢复',function()
        for _,failure in ipairs({'cancelRejected','rejectDodge'})do
            local s,core,c,h,a,p,d,press,flush,toggle=setup();toggle();c[failure]=true
            press('/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge');flush();eq(core.locked,true);eq(d.bIsActive,false)
            if failure=='rejectDodge'then c.now=c.now+.21;s:update(c);eq(a.bIsActive,true)end
        end
    end)
    test('移动保留B架势，攻击等其他动作退出，格挡和B长按输入不误退出',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m=setup();toggle()
        h.TryActivateAbilitiesByTagAndInput(nil,c.asc,{name='/PBZInput/InputActions/IA_Execution_Hold.IA_Execution_Hold'})
        eq(core.locked,true)
        h.TryActivateAbilitiesByTagAndInput(nil,c.asc,{name='/PBZInput/InputActions/IA_AttackL_Press.IA_AttackL_Press'})
        eq(core.locked,false)
        toggle();eq(core.locked,true);m.v.X=1;s:update(c);eq(core.locked,true);eq(a.bIsActive,true)
        m.v.X=-1;m.v.Y=1;c.now=c.now+.1;s:update(c);eq(core.locked,true)
        m.v.X=0;m.v.Y=0;toggle();eq(core.locked,false)
    end)
    test('持续移动不清除B架势闪身后的恢复，恢复后攻击仍能退出',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m=setup();toggle();m.v.X=1
        press(DODGE);flush();eq(d.bIsActive,true);eq(core.locked,true)
        s:update(c);eq(core.locked,true)
        d.bIsActive=false;c.now=c.now+.2;s:update(c);c.now=c.now+.11;s:update(c)
        eq(a.bIsActive,true);eq(core.locked,true);eq(a['Stance Key Down'],true)
        h.TryActivateAbilitiesByTagAndInput(nil,c.asc,{name='/PBZInput/InputActions/IA_AttackL_Press.IA_AttackL_Press'})
        eq(core.locked,false)
    end)
    test('死亡换图时间回退清除B模式和待派发，不让旧请求作用新角色',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup()
        press(B);c.scope='new';s:trackScope(c);flush();eq(core.locked,false)
        toggle();eq(core.locked,true);c.now=c.now-1;s:trackScope(c);eq(core.locked,false)
        toggle();c.alive=false;s:update(c);eq(core.locked,false);eq(s.scope,nil)
    end)
    test('受到演出或破防取消架势，普通恢复激活最多五次',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags=setup();toggle()
        tags['CharacterState.Stand.Break']=1;s:update(c);eq(core.locked,false)
        tags['CharacterState.Stand.Break']=0;c.rejectResume=true;a.bIsActive=false;toggle()
        for i=1,8 do c.now=c.now+.21;s:update(c)end
        eq(core.locked,false);eq(s.resumeAttempts,0)
    end)
    test('暂停和菜单不改架势，原生其他动作结束后不会擅自恢复B锁定',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup();toggle()
        c.paused=true;s:update(c);eq(core.locked,true);c.paused=false
        c.ignored=true;s:update(c);eq(core.locked,true);c.ignored=false
        local other={name='attack',bIsActive=true,GetAvatarActorFromActorInfo=function()return c.pawn end,
            IsA=function()return false end}
        c.asc.LocalAnimMontageInfo.AnimatingAbility=other;s:update(c);eq(core.locked,false)
        other.bIsActive=false;c.now=c.now+1;s:update(c);eq(core.locked,false)
    end)
    test('退役逐帧物理诊断，未派发的物理按键不自动切架势或准备动画',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs=setup()
        c.physical={[B]=true,[GUARD]=true}
        s:pollDodge(c);flush()
        eq(core.locked,false);eq(c.asc.resumes,nil);eq(a.exited,nil);eq(c.preloads,nil)
        local found=false
        for _,line in ipairs(logs)do if line:find('physical_B_down',1,true)then found=true end end
        eq(found,false)
        c.physical={};c.now=c.now+.3;s:pollDodge(c);flush()
        eq(core.locked,false);eq(core.rawLB,false)
        for i=1,120 do c.physical={[B]=i%2==0};c.now=c.now+.01;s:pollDodge(c)end
        eq(s.traceCount,nil);eq(core.locked,false);eq(c.asc.resumes,nil)
    end)
    test('非软剑空闲逐帧兜底休眠，首次B原生输入与装备恢复后的兜底均可用',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup();c.otherWeapon=true;s:update(c)
        c.contextReads=0;c.holdingReads=0
        for i=1,120 do s:pollDodge()end
        eq(c.contextReads,0);eq(c.holdingReads,0);eq(s:watchDodge(),false)
        c.otherWeapon=false
        -- Native dispatch handles the very first B before periodic discovery.
        toggle();eq(core.locked,true);eq(a.bIsActive,true)
        toggle();eq(core.locked,false)
        c.scope='loaded';s:update(c);eq(s:watchDodge(),true)
        s:pollDodge(c);eq(core.locked,false)
        toggle();eq(core.locked,true)
    end)
    test('输入时钟偏移不延迟B接管剑花，闪避用接收时间排队，松手残留不补触发',function()
        for _,offset in ipairs({4.770604,-7.25})do
            local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards,instances,inputs=setup()
            c.now=20;c.inputClockOffset=offset
            press(B)
            local flower={name='flower',GetClass=function()return{name=FLOWER}end,GetAvatarActorFromActorInfo=function()return c.pawn end}
            eq(h.FlowerCan(flower),false)
            flush();s:update(c);eq(core.locked,true);eq(a.bIsActive,true)
            instances[inputs[B]].TriggerEvent=16;instances[inputs[B]].ElapsedTriggeredTime=0
            s:pollDodge(c);flush();eq(core.locked,true)
            press(DODGE);flush();eq(d.bIsActive,true);eq(c.preloads,1)
            d.bIsActive=false;s:unlock('test_end',true,true)
            c.now=c.now+math.abs(offset)+.2;s:pollDodge(c);flush();eq(core.locked,false)
        end
    end)
    test('首次只看到B旧释放记录不会开启架势，重复帧不重切，释放后新按压可退出',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards,instances,inputs=setup()
        local i=instances[inputs[B]];i.LastTriggeredWorldTime=100;i.TriggerEvent=16;i.ElapsedTriggeredTime=0
        s:pollDodge(c);flush();eq(core.locked,false)
        c.now=100.05;s:pollDodge(c);flush();eq(core.locked,false)
        c.inputClockOffset=4.77;toggle();eq(core.locked,true)
        s:pollDodge(c);flush();eq(core.locked,true)
        i.TriggerEvent=16;i.ElapsedTriggeredTime=0;s:pollDodge(c)
        toggle();eq(core.locked,false)
    end)
    test('异钟输入认领仍受本地排队期限和QTE变化约束，不延后抢键',function()
        for _,kind in ipairs({'expired','qte'})do
            local s,core,c,h,a,p,d,press,flush=setup()
            c.inputClockOffset=4.770604;press(B)
            if kind=='expired'then c.now=c.now+.2 else c.qte='Execution'end
            flush();eq(core.locked,false)
            c.qte=nil;c.now=c.now+5;s:pollDodge(c);flush();eq(core.locked,false)
        end
    end)
    test('长按架势也能闪身，原生释放持键标签后发动普通闪避，按住则恢复但不上锁',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards=setup()
        p['On Stance Key Down'](p);a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
        eq(core.locked,false);eq(s:retains(c),true)
        press(DODGE);flush()
        eq(c.preloads,1);eq(d.bIsActive,true);eq(tags[HOLD],0)
        eq(s.rawGuard,true);eq(core.rawLB,true);eq(core.locked,false)
        eq(#guards,1);eq(c.nativeReleases,1)
        d.bIsActive=false;c.now=c.now+.2;s:update(c);c.now=c.now+.11;s:update(c)
        eq(tags[HOLD],1);eq(c.nativePresses,2);eq(a.bIsActive,true);eq(core.locked,false)
        eq(#guards,1);eq(s.guardHandoff,nil);eq(s.holdDodge,nil)
        p['On Stance Key Release'](p);a['Stance Key Down']=false;h['On Stance Key Up'](a)
        a.bIsActive=false;h.K2_OnEndAbility(a);c.now=c.now+1;s:update(c)
        eq(core.locked,false);eq(a.bIsActive,false);eq(tags[HOLD],0)
    end)
    test('长按闪身途中松手，不补回防御标签或架势，不把合成释放当充金松手',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards=setup()
        p['On Stance Key Down'](p);a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
        press(DODGE);flush();eq(d.bIsActive,true);eq(#guards,1)
        p['On Stance Key Release'](p);eq(#guards,2);eq(guards[2],false)
        d.bIsActive=false;c.now=c.now+1;s:update(c)
        eq(c.nativePresses,1);eq(tags[HOLD],0);eq(core.locked,false);eq(a.bIsActive,false)
        eq(c.asc.resumes,nil);eq(s.holdDodge,nil);eq(s.guardHandoff,nil)
    end)
    test('长按闪身原生拒绝时还原防御标签且不锁定，取消失败不交接原生状态',function()
        for _,kind in ipairs({'rejectDodge','cancelRejected'})do
            local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards=setup()
            p['On Stance Key Down'](p);a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
            c[kind]=true;press(DODGE);flush()
            eq(d.bIsActive,false);eq(core.locked,false);eq(tags[HOLD],1);eq(s.rawGuard,true)
            eq(#guards,1)
            if kind=='rejectDodge'then
                c.now=c.now+.2;s:update(c);eq(a.bIsActive,true);eq(c.nativeReleases,1)
            else eq(c.nativeReleases,nil);eq(a.bIsActive,true)end
        end
    end)
    test('B常驻同时按着防御也交接持键标签，内部释放不改变充金物理输入',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards=setup();toggle()
        p['On Stance Key Down'](p);press(DODGE);flush()
        eq(d.bIsActive,true);eq(tags[HOLD],0);eq(core.locked,true);eq(#guards,1)
        p['On Stance Key Release'](p);eq(#guards,2);eq(core.locked,true)
        d.bIsActive=false;c.now=c.now+.2;s:update(c);c.now=c.now+.11;s:update(c)
        eq(a.bIsActive,true);eq(core.locked,true);eq(tags[HOLD],0);eq(c.nativePresses,1)
    end)
    test('长按闪身换世界不把旧被动按回新角色，其他动作输入取消临时续接',function()
        for _,kind in ipairs({'scope','attack'})do
            local s,core,c,h,a,p,d,press,flush,toggle,tags=setup()
            p['On Stance Key Down'](p);a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
            press(DODGE);flush();eq(d.bIsActive,true)
            if kind=='scope'then c.scope='new';s:trackScope(c)
            else h.TryActivateAbilitiesByTagAndInput(nil,c.asc,{name='/PBZInput/InputActions/IA_AttackL_Press.IA_AttackL_Press'})end
            d.bIsActive=false;c.now=c.now+1;s:update(c)
            eq(core.locked,false);eq(s.holdDodge,nil);eq(c.asc.resumes,nil)
            if kind=='scope'then eq(c.nativePresses,1);eq(tags[HOLD],0)end
        end
    end)
    test('原生架势闪避资格当帧让出给交替普通闪避，未进入架势和其他玩家不拦截',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags,m,logs,guards,instances,inputs=setup()
        local native={name='native stance dodge',GetClass=function()return{name=NORMAL:gsub('AdvancedDash','StanceDash')}end,
            GetAvatarActorFromActorInfo=function()return c.pawn end}
        eq(h.DodgeCan(native,{AvatarActor=c.pawn}),nil)
        p['On Stance Key Down'](p);a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
        local other={name='other pawn'}
        local foreign={name='foreign stance dodge',GetClass=native.GetClass,GetAvatarActorFromActorInfo=function()return other end}
        eq(h.DodgeCan(foreign,{AvatarActor=other}),nil)
        c.now=c.now+.1;local i=instances[inputs[DODGE]]
        i.LastTriggeredWorldTime=c.now+4.77;i.TriggerEvent=1;i.ElapsedTriggeredTime=.016
        eq(h.DodgeCan(native,{AvatarActor=c.pawn}),false)
        flush();eq(d.bIsActive,true);eq(core.locked,false);eq(tags[HOLD],0)
        eq(h.DodgeCan(native,{AvatarActor=c.pawn}),false)
    end)
    test('闪身只认新闪避按压，B/长按自身不授予自动闪身，零杀气不限制手动请求',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup();toggle()
        eq(s:consumeManualDodge(c),false);c.poor=true
        press(DODGE);flush();eq(d.bIsActive,true);eq(s:consumeManualDodge(c),true)
        eq(s:consumeManualDodge(c),false)
    end)
    test('闪身原生结束后排队直接回架势循环，无额外等待和重复起手，普通B起手保留',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup();toggle();eq(c.enters,1);eq(c.loops,nil)
        press(DODGE);flush();eq(a.bIsActive,false)
        eq(type(s.dodgeEnded),'function');s:dodgeEnded(d,d.ActivationCount)
        flush();eq(a.bIsActive,false) -- End callback may precede bIsActive=false.
        d.bIsActive=false;s:dodgeEnded(d,d.ActivationCount);flush()
        eq(a.bIsActive,true);eq(c.enters,1);eq(c.loops,1);eq(s.returnToLoop,nil)
        toggle();toggle();eq(c.enters,2);eq(c.loops,1)
    end)
    test('长按闪身恢复也跳过起手，原生按键交接前保留续接标记',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags=setup()
        p['On Stance Key Down'](p);a.bIsActive=true;a['Stance Key Down']=true;h.K2_ActivateAbility(a)
        press(DODGE);flush();d.bIsActive=false;c.nativePressActivates=true
        eq(type(s.dodgeEnded),'function');s:dodgeEnded(d,d.ActivationCount);flush()
        eq(tags[HOLD],1);eq(c.loops,1);eq(c.enters,nil);eq(core.locked,false)
    end)
    test('周期兜底同样立即恢复循环，不等0.1秒，不重新放剑再背剑',function()
        local s,core,c,h,a,p,d,press,flush,toggle=setup();toggle();eq(c.enters,1)
        press(DODGE);flush();eq(d.bIsActive,true)
        eq(h['Play Stance Enter on Activate']and h['Play Stance Enter on Activate'](a),nil)
        d.bIsActive=false;c.now=c.now+.2;s:update(c)
        eq(a.bIsActive,true);eq(c.enters,1);eq(c.loops,1)
        c.now=c.now+.11;s:update(c);eq(c.enters,1);eq(c.loops,1)
    end)
    test('收尾队列遇到松手攻击换图演出或QTE不重起架势，迟到与错误代次不抢动作',function()
        for _,kind in ipairs({'release','attack','scope','sequence','qte','generation'})do
            local s,core,c,h,a,p,d,press,flush,toggle,tags=setup()
            if kind=='release'then
                p['On Stance Key Down'](p);a.bIsActive=true;h.K2_ActivateAbility(a)
            else toggle()end
            press(DODGE);flush();d.bIsActive=false
            eq(type(s.dodgeEnded),'function');s:dodgeEnded(d,d.ActivationCount)
            if kind=='release'then p['On Stance Key Release'](p)
            elseif kind=='attack'then h.TryActivateAbilitiesByTagAndInput(nil,c.asc,{name='/PBZInput/InputActions/IA_AttackL_Press.IA_AttackL_Press'})
            elseif kind=='scope'then c.scope='new'
            elseif kind=='sequence'then tags['CharacterState.Native.Sequence']=1
            elseif kind=='qte'then c.qte='Execution'
            else d.bIsActive=true;d.ActivationCount=d.ActivationCount+1 end
            flush();eq(a.bIsActive,false);eq(c.loops,nil)
        end
    end)
    test('关闭B常驻时放行原输入且保留长按防御和手动闪身',function()
        local s,core,c,h,a,p,d,press,flush,toggle,tags=setup()
        local custom={};for k,v in pairs(cfg)do custom[k]=v end
        custom.stanceToggleEnabled=false;core.cfg=custom
        local allowed,why=s:canToggle(c);eq(allowed,false);eq(why,'disabled_by_config')
        toggle();eq(core.locked,false);eq(s.claim,nil);eq(s.toggleQueued,nil)
        eq(h.FlowerCan(a,{AvatarActor=c.pawn}),nil)
        p['On Stance Key Down'](p);a.bIsActive=true;h.K2_ActivateAbility(a)
        eq(core.rawLB,true);eq(core.locked,false)
        press(DODGE);flush();eq(d.bIsActive,true)
        p['On Stance Key Release'](p);eq(core.rawLB,false);eq(core.locked,false)
    end)
    test('未持剑保留共享输入和加载监听，专属架势钩子延后补齐',function()
        local old,core,c=setup()
        local native
        -- Capture this module's existing adapter through a minimal equivalent
        -- environment; no native action or input is executed by installation.
        local registrations,privateReads={},0
        native={find=function(path)
            if path:find('/Abilities/SlitheringSword/',1,true)then privateReads=privateReads+1 end
            return {GetFunctionFlags=function()return path:find('/Script/',1,true)==1 and 0x400 or 0 end}
        end,log=function()end}
        RegisterHook=function(path)registrations[path]=true end
        local s=Stance.new(native,core)
        eq(s:install(false),false);eq(s.sharedReady,true);eq(privateReads,0)
        eq(registrations[SWORD..':K2_CanActivateAbility'],nil)
        eq(registrations['/Script/SGameInputSystem.AbilityInputUtils:TryActivateAbilitiesByTagAndInput'],true)
        eq(s:install(true),true);eq(registrations[SWORD..':K2_CanActivateAbility'],true)
        eq(s:install(false),true)
    end)
    return rows,count
end
