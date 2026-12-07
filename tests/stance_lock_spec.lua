return function(Stance,Core,cfg)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)
        local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}
    end
    local function setup()
        local path='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
        local breakPath='/PBZCombatAsset/ActorData/Players/Hun/Abilities/BreakEscape/GA_Hun_BreakEscape.GA_Hun_BreakEscape_C:K2_ActivateAbility'
        local crouchPath='/SGameLocomotionDriver/Input/IA_Crouch.IA_Crouch'
        local dodgePath='/PBZDeflectSystem/Input/IA_Dodge.IA_Dodge'
        local hooks,objects,tags,logs={},{},{['CharacterState.Space.Ground']=1},{}
        local function object(name,fields)
            local o=fields or {};o.name=name;o.GetAddress=function()return o end;return o
        end
        local crouch=object(crouchPath)
        local dodgeInput=object(dodgePath)
        objects[crouchPath]=crouch
        objects[dodgePath]=dodgeInput
        objects[path]=object(path)
        local instance={LastTriggeredWorldTime=0,TriggerEvent=0,ElapsedTriggeredTime=0}
        local dodgeInstance={LastTriggeredWorldTime=0,TriggerEvent=0}
        local pawn=object('pawn',{CharacterMovement=object('movement',{bWantsToCrouch=false})})
        local input=object('Input',{ActionInstanceData={
            Contains=function(_,key)eq(key==crouch or key==dodgeInput,true);return true end,
            Find=function(_,key)eq(key==crouch or key==dodgeInput,true);return key==crouch and instance or dodgeInstance end}})
        local c={scope='world',world=object('world'),alive=true,now=1,pawn=pawn,pc={PlayerInput=input},asc={}}
        c.asc=object('asc')
        local component=object('ability input',{AbilitySystem=c.asc})
        function pawn:GetComponentByClass()return component end
        function component:ForceActivateExternalActionAbilityByTag(abilityTag,action,priority)
            eq(abilityTag.TagName,'Ability.Action.Hun.Dash');eq(action,dodgeInput);eq(priority,-1)
            self.attempts=(self.attempts or 0)+1
            if self.onDodge then return self.onDodge() end
            return false
        end
        local ability=object('stance',{bIsActive=true,['Stance Key Down']=true,
            GetClass=function()return objects[path]end,GetAvatarActorFromActorInfo=function()return pawn end})
        local passive=object('passive',{GetAvatarActorFromActorInfo=function()return pawn end})
        ability['Go To Stance Or End']=function(self,enter,exit)
            eq(enter,false);self.usedExit=exit
        end
        function c.asc:GetGameplayTagCount(tag)return tags[tag.TagName]or 0 end
        function c.asc:TryActivateAbilityByClass(class,remote)
            eq(class,objects[path]);eq(remote,false)
            self.resumes=(self.resumes or 0)+1
            ability.bIsActive=true
            hooks.K2_ActivateAbility(ability)
            return true
        end
        local n={context=function()return c end,valid=function(o)return type(o)=='table' and o.name~=nil end,
            path=function(o)return o.name end,object=function(o)return o end,unwrap=function(o)return o end,
            ref=function(o)return o end,resolve=function(o)return o end,sameRef=function(a,b)return a==b end,
            log=function(message)logs[#logs+1]=message end,softSword=function()return c.softSword~=false end}
        function n.forceCancelAction(_,target)
            target.cancels=(target.cancels or 0)+1
            if target.rejectCancel then return false end
            target.bIsActive=false
            if target==ability then hooks.K2_OnEndAbility(ability,true) end
            return true
        end
        local game={IsGamePaused=function()return false end}
        n.find=function(name)
            if name=='/Script/Engine.Default__GameplayStatics' then return game end
            if name==path and c.stanceClassMissing then return nil end
            return objects[name] or {GetFunctionFlags=function()return 0 end}
        end
        FName=function(x)return x end
        RegisterHook=function(name,fn)
            local key=name==breakPath and 'BreakEscape' or name:match(':([^:]+)$')
            if name==path..':K2_CanActivateAbility' then key='StanceCanActivate' end
            hooks[key]=fn
        end
        local core=Core.new(cfg);local s=Stance.new(n,core)
        eq(s:install(),true)
        hooks['K2_ActivateAbility'](ability)
        local function press(time)
            c.now=time;instance.LastTriggeredWorldTime=time
            instance.TriggerEvent=1;instance.ElapsedTriggeredTime=.016
            s:update(c)
        end
        return s,core,c,hooks,passive,ability,press,tags,instance,logs,dodgeInstance,component
    end
    local function lock(s,c,h,passive)
        h['On Stance Key Down'](passive)
        c.now=c.now+.5
        s:update(c)
    end
    test('架势中每次新闪避只请求一次，并在闪避结束后续接原锁',function()
        local s,core,c,h,passive,a,_,_,_,_,input,component=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        c.now=2;input.LastTriggeredWorldTime=1.75;input.TriggerEvent=1;s:pollDodge(c)
        eq(component.attempts,nil);eq(core.locked,true)
        local dodge={name='dodge',bIsActive=true,GetAvatarActorFromActorInfo=function()return c.pawn end}
        function component.onDodge()
            eq(a.bIsActive,false);s:dodgeStarted(dodge);return true
        end
        input.LastTriggeredWorldTime=2
        eq(h['Can Activate Ability On Frame'](passive),false)
        eq(h['Try Get Result Data'](a),false)
        s:pollDodge(c);s:pollDodge(c)
        eq(a.cancels,1);eq(component.attempts,1);eq(core.locked,true);eq(c.asc.resumes,nil)
        eq(h['Can Activate Ability On Frame'](passive),false)
        c.now=2.3;s:update(c);eq(c.asc.resumes,nil)
        dodge.bIsActive=false;c.now=2.5;s:update(c)
        c.now=2.65;s:update(c);eq(c.asc.resumes,1);eq(core.locked,true)
        eq(h['Can Activate Ability On Frame'](passive),nil)
    end)
    test('真实闪避打断格挡，原生拒绝后不重复尝试且保留锁定',function()
        local s,core,c,h,passive,a,_,_,_,_,input,component=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        local guard={name='hold',bIsActive=true,GetAddress=function(self)return self end,
            GetAvatarActorFromActorInfo=function()return c.pawn end,GetClass=function(self)return self end,
            IsA=function()return true end}
        c.asc.LocalAnimMontageInfo={AnimatingAbility=guard}
        c.now=2;input.LastTriggeredWorldTime=2
        s:pollDodge(c);s:pollDodge(c)
        eq(guard.cancels,1);eq(a.cancels,1);eq(component.attempts,1)
        eq(h['Can Activate Ability On Frame'](passive),nil)
        eq(core.locked,true)
        c.now=2.2;s:update(c);eq(c.asc.resumes,1)
    end)
    test('非防御动作和已经破防时不接管闪避',function()
        local s,core,c,h,passive,a,_,tags,_,_,input,component=setup()
        lock(s,c,h,passive)
        local attack={name='attack',bIsActive=true,GetAddress=function(self)return self end,
            GetAvatarActorFromActorInfo=function()return c.pawn end,IsA=function()return false end}
        c.asc.LocalAnimMontageInfo={AnimatingAbility=attack}
        c.now=2;input.LastTriggeredWorldTime=2
        eq(h['Can Activate Ability On Frame'](passive),nil)
        s:pollDodge(c);eq(a.cancels,nil);eq(attack.cancels,nil)
        tags['CharacterState.Stand.Break']=1;attack.bIsActive=false
        c.now=2.2;input.LastTriggeredWorldTime=2.2;s:pollDodge(c)
        eq(a.cancels,nil);eq(component.attempts,nil);eq(core.locked,true)
    end)
    test('实际维持架势满半秒自动锁定，松防维持，蹲伏解锁',function()
        local s,core,c,h,passive,a,press=setup()
        h['On Stance Key Down'](passive)
        press(1.2);eq(core.locked,false)
        c.now=1.499;s:update(c);eq(core.locked,false)
        c.now=1.5;s:update(c);eq(core.locked,true)
        c.pawn.CharacterMovement.bWantsToCrouch=true
        h['On Stance Key Release'](passive);eq(core.rawLB,false)
        a['Stance Key Down']=false;h['On Stance Key Up'](a)
        eq(a['Stance Key Down'],true);eq(a.usedExit,nil)
        press(2.4);eq(core.locked,false);eq(a['Stance Key Down'],false);eq(a.usedExit,true)
        eq(c.pawn.CharacterMovement.bWantsToCrouch,false)
    end)
    test('按住防御时蹲伏解锁，松开防御后才可开始下一次锁定',function()
        local s,core,c,h,passive,a,press=setup()
        lock(s,c,h,passive);eq(core.locked,true)
        press(2.4);eq(core.locked,false);eq(core.rawLB,true);eq(a['Stance Key Down'],true);eq(a.usedExit,nil)
        c.now=4;s:update(c);eq(core.locked,false)
        h['On Stance Key Release'](passive)
        h['On Stance Key Down'](passive)
        c.now=4.499;s:update(c);eq(core.locked,false)
        c.now=4.5;s:update(c);eq(core.locked,true)
    end)
    test('防御未进入架势不计时，松防或架势结束会清除未满的计时',function()
        local s,core,c,h,passive,a=setup()
        a.bIsActive=false;h.K2_OnEndAbility(a,true)
        h['On Stance Key Down'](passive)
        c.now=2;s:update(c);eq(core.locked,false)
        a.bIsActive=true;h.K2_ActivateAbility(a)
        c.now=2.4;h['On Stance Key Release'](passive);h['On Stance Key Down'](passive)
        c.now=2.8;s:update(c);eq(core.locked,false)
        a.bIsActive=false;h.K2_OnEndAbility(a,true)
        a.bIsActive=true;c.now=3.4;h.K2_ActivateAbility(a)
        c.now=3.899;s:update(c);eq(core.locked,false)
        c.now=3.9;s:update(c);eq(core.locked,true)
    end)
    test('破防与原生脱身动作期间保留锁定，动作结束后恢复同一次锁定',function()
        local s,core,c,h,passive,a,press,tags,_,logs=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        tags['CharacterState.Stand.Break']=1;s:update(c)
        eq(core.locked,true);eq(a['Stance Key Down'],false);eq(c.asc.resumes,nil)
        a.bIsActive=false;h.K2_OnEndAbility(a,true)
        local escape={name='escape',bIsActive=true,ActivationCount=1,GetAddress=function(self)return self end,
            GetAvatarActorFromActorInfo=function()return c.pawn end}
        h.BreakEscape(escape)
        tags['CharacterState.Stand.Break']=0
        c.now=2.5;s:update(c);eq(c.asc.resumes,nil);eq(core.locked,true)
        escape.bIsActive=false;c.now=3;s:update(c);eq(c.asc.resumes,nil)
        c.now=3.2;s:update(c);eq(c.asc.resumes,1);eq(core.locked,true);eq(core.rawLB,false)
        local messages=table.concat(logs,'\n')
        eq(messages:find('STANCE SUSPEND id=1 reason=guard_break',1,true)~=nil,true)
        eq(messages:find('STANCE RETAIN id=1 reason=guard_break_recovered',1,true)~=nil,true)
        eq(messages:find('STANCE EXIT ',1,true),nil)
    end)
    test('破防后最多尝试五次续接，拒绝时保留锁定状态',function()
        local s,core,c,h,passive,a,press,tags=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        tags['CharacterState.Stand.Break']=1;s:update(c)
        a.bIsActive=false;h.K2_OnEndAbility(a,true)
        tags['CharacterState.Stand.Break']=0;c.now=3;s:update(c)
        local attempts=0
        function c.asc:TryActivateAbilityByClass()attempts=attempts+1;return false end
        for tick=1,10 do c.now=3+tick*.25;s:update(c) end
        eq(attempts,5);eq(core.locked,true);eq(s.nextResume,nil)
        press(6);eq(core.locked,false)
    end)
    test('连续闪避结束后恢复架势，原生暂拒时等待重试',function()
        local s,core,c,h,passive,a,press,_,_,logs=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        local function dodge(name)
            return {name=name,bIsActive=true,GetAddress=function(self)return self end,
                GetClass=function(self)return self end,GetAvatarActorFromActorInfo=function()return c.pawn end}
        end
        local first,second=dodge('dodge 1'),dodge('dodge 2')
        a.bIsActive=false;h.K2_OnEndAbility(a,true);s:dodgeStarted(first)
        c.now=2.5;s:update(c);eq(c.asc.resumes,nil)
        s:dodgeStarted(second);first.bIsActive=false
        c.now=3;s:update(c);eq(c.asc.resumes,nil);eq(core.locked,true)
        second.bIsActive=false;c.now=3.1;s:update(c)
        local nativeResume=c.asc.TryActivateAbilityByClass
        local rejected=0
        function c.asc:TryActivateAbilityByClass(class,remote)
            if rejected==0 then rejected=1;return false end
            return nativeResume(self,class,remote)
        end
        c.now=3.25;s:update(c);eq(rejected,1);eq(core.locked,true);eq(c.asc.resumes,nil)
        c.now=3.5;s:update(c);eq(c.asc.resumes,1);eq(core.locked,true);eq(core.rawLB,false)
        local messages=table.concat(logs,'\n')
        eq(messages:find('STANCE RETAIN id=1 reason=dodge_ended',1,true)~=nil,true)
        eq(messages:find('STANCE EXIT ',1,true),nil)
    end)
    test('处决暂时让出架势，收招后沿用原锁定并保留真实防御状态',function()
        local s,core,c,h,passive,a,press,tags=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        local executing='CharacterState.AbilityState.InSpecialPerform'
        c.now=2.25;tags[executing]=1;c.softSword=false
        a.bIsActive=false;h.K2_OnEndAbility(a)
        c.now=3;s:update(c);eq(core.locked,true);eq(c.asc.resumes,nil)
        tags[executing]=0;c.softSword=true
        c.now=4;s:update(c);eq(core.locked,true);eq(c.asc.resumes,nil)
        c.now=4.15;s:update(c);eq(c.asc.resumes,1);eq(core.rawLB,false)
        press(4.3);eq(core.locked,false);eq(a.usedExit,true)
    end)
    test('延后续接直到本地当前动作结束，原生架势立即退出时停止重启',function()
        local s,core,c,h,passive,a,press=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        a.bIsActive=false;h.K2_OnEndAbility(a)
        local attack={name='attack',bIsActive=true,GetAvatarActorFromActorInfo=function()return c.pawn end}
        c.asc.LocalAnimMontageInfo={AnimatingAbility=attack}
        c.now=2.5;s:update(c);eq(c.asc.resumes,nil);eq(core.locked,true)
        attack.bIsActive=false;c.now=2.6;s:update(c);eq(c.asc.resumes,1)
        a.bIsActive=false;h.K2_OnEndAbility(a)
        c.now=2.8;s:update(c);eq(c.asc.resumes,1);eq(core.locked,false)
        c.now=4;s:update(c);eq(c.asc.resumes,1)
    end)
    test('一次续接遭原生拒绝后不自动重试',function()
        local s,core,c,h,passive,a,press=setup()
        lock(s,c,h,passive)
        h['On Stance Key Release'](passive)
        a.bIsActive=false;h.K2_OnEndAbility(a)
        local attempts=0
        function c.asc:TryActivateAbilityByClass()attempts=attempts+1;return false end
        c.now=2.5;s:update(c);eq(attempts,1);eq(core.locked,false)
        c.now=4;s:update(c);eq(attempts,1)
    end)
    test('死亡、同角色读档、计时重置和换图清除锁定及输入状态',function()
        for _,change in ipairs({'death','world','clock','reload'})do
            local s,core,c,h,passive,a,press=setup()
            lock(s,c,h,passive)
            if change=='death' then c.alive=false
            elseif change=='world' then c.scope='other'
            elseif change=='clock' then c.now=.01
            else h.EndPBZLoadingScreen() end
            s:update(c);eq(core.locked,false);eq(core.rawLB,false)
        end
    end)
    test('各入口只发出一次带编号和明确原因的退锁记录',function()
        local cases={
            crouch_pressed=function(_,_,_,_,_,press)press(2.4)end,
            soft_sword_tag_missing=function(s,_,c)c.softSword=false;s:update(c)end,
            player_dead=function(s,_,c)c.alive=false;s:update(c)end,
            context_unavailable=function(s)s:update(nil)end,
            context_error=function(s)s:update(nil,'context failed')end,
            world_changed=function(s,_,c)c.world={name='new world'};c.scope='new';s:update(c)end,
            player_scope_changed=function(s,_,c)c.scope='new player';s:update(c)end,
            world_time_reset=function(s,_,c)c.now=.5;s:update(c)end,
            loading_screen_ended=function(_,_,_,h)h.EndPBZLoadingScreen()end,
            native_stance_class_missing=function(s,_,c,h,a)
                a.bIsActive=false;h.K2_OnEndAbility(a,true);c.stanceClassMissing=true;c.now=2.5;s:update(c)
            end,
            native_resume_rejected=function(s,_,c,h,a)
                a.bIsActive=false;h.K2_OnEndAbility(a,true)
                function c.asc:TryActivateAbilityByClass()return false end
                c.now=2.5;s:update(c)
            end,
            native_stance_ended_early=function(s,_,c,h,a)
                a.bIsActive=false;h.K2_OnEndAbility(a,true);c.now=2.5;s:update(c)
                a.bIsActive=false;h.K2_OnEndAbility(a,true);c.now=2.8;s:update(c)
            end,
            update_error=function(s)s:unlock('update_error',true,true,'synthetic update failure')end,
            core_reset=function(_,core)core:reset('fixture')end,
            core_execution=function(_,core)core:execution('fixture')end,
            core_interrupt=function(_,core)core:interruptStance()end,
        }
        for reason,exit in pairs(cases)do
            local s,core,c,h,passive,a,press,tags,_,logs=setup()
            lock(s,c,h,passive)
            h['On Stance Key Release'](passive)
            exit(s,core,c,h,a,press,tags)
            eq(core.locked,false)
            local lock,exits=0,0
            for _,message in ipairs(logs)do
                if message:find('STANCE LOCK id=1 reason=stance_held ',1,true) then lock=lock+1 end
                if message:find('STANCE EXIT ',1,true) then
                    exits=exits+1
                    eq(message:find('id=1 reason='..reason..' physical_guard=false ',1,true)~=nil,true)
                end
            end
            eq(lock,1);eq(exits,1)
        end
    end)
    test('自动闪身准备后原被动与已激活架势格挡门控互斥，退出后恢复',function()
        local s,core,c,h,passive,a=setup()
        lock(s,c,h,passive)
        local enabled,observed=true,0
        s.autoDefense={shouldYield=function(_,context)eq(context,c);return enabled end,
            guardYielded=function()observed=observed+1 end}
        eq(h['Can Activate Ability On Frame'](passive),false)
        eq(h['Try Get Result Data'](a),false);eq(observed,2)
        enabled=false
        eq(h['Can Activate Ability On Frame'](passive),nil)
        eq(h['Try Get Result Data'](a),nil);eq(observed,2)
    end)
    return rows,count
end
