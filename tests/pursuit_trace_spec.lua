return function(M)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/ShachiAbility/ThunderSpear/GA_ThunderSpear_Execution.GA_ThunderSpear_Execution_C'
    local function setup()
        local out,reads={},0
        local world={name='world',valid=true}
        local target={name='target',valid=true,GetWorld=function()return world end,K2_GetActorLocation=function()return {X=200,Y=0,Z=0}end}
        local pawn={name='pawn',valid=true,CustomTimeDilation=1,CharacterMovement={valid=true,MovementMode=1}}
        pawn.GetVelocity=function()reads=reads+1;return {X=0,Y=0,Z=0}end
        pawn.K2_GetActorLocation=function()return {X=0,Y=0,Z=0}end
        pawn.GetActorTimeDilation=function()return 1 end;pawn.GetDistanceTo=function()return 200 end
        local montage={name='montage',valid=true}
        local anim={valid=true,RootMotionMode=1,GetOwningActor=function()return pawn end,GetCurrentActiveMontage=function()return montage end,
            Montage_GetPosition=function()return .25 end,Montage_GetPlayRate=function()return 1 end}
        pawn.Mesh={valid=true,GetAnimInstance=function()return anim end}
        local class={name=CLASS,valid=true}
        local task={name='task',valid=true,Timeline={name='ExecutionTimeline',valid=true},CurrentTime=.5}
        local a={name='ability',valid=true,ActivationCount=1,bIsActive=true,['Execution Info']={StartTime=0},
            GetClass=function()return class end,GetAvatarActorFromActorInfo=function()return pawn end,GetPlayTimelineTask=function()return task end}
        local asc={LocalAnimMontageInfo={AnimatingAbility=a},GetGameplayTagCount=function()return 1 end}
        local n={valid=function(o)return type(o)=='table'and o.valid==true end,
            resolve=function(r)return type(r)=='table'and r.valid and r or nil end,
            ref=function(o)return o end,sameRef=function(a,b)return a==b end,
            path=function(o)return o.name end,object=function(o)return o end,log=function(v)out[#out+1]=v end}
        FName=function(v)return v end
        local c={now=1,scope='scope',alive=true,pawn=pawn,world=world,asc=asc}
        return M.new(n),n,c,{scope=c.scope,execution=class},target,a,out,function()return reads end,task
    end
    test('专项追击日志空闲零原生读取且只覆盖雷霆枪',function()
        local s,n,c,edge,target,a,out,reads=setup()
        s:update(c);eq(reads(),0);eq(#out,0)
        edge.execution.name='another pursuit';s:begin(c,edge,target,'input');eq(s.count,0);eq(reads(),0)
    end)
    test('输入到派发保持同一采集并记录原生时间线与蒙太奇进度',function()
        local s,n,c,edge,target,a,out,reads,task=setup()
        s:begin(c,edge,target,'input');s:begin(c,edge,target,'dispatch');eq(s.count,1)
        s:event(c,'timeline',a,function()return 'offset=0 rate=1'end)
        eq(s.active.activation,1);eq(s.active.events,1)
        local joined=table.concat(out,'\n')
        eq(joined:find('timelineTask=task time=0.5000 timeline=ExecutionTimeline',1,true)~=nil,true)
        eq(joined:find('anim=montage position=0.2500 rate=1.0000',1,true)~=nil,true)
        eq(joined:find('offset=0 rate=1',1,true)~=nil,true)
        eq(task.CurrentTime,.5);eq(a['Execution Info'].StartTime,0);eq(c.pawn.CustomTimeDilation,1)
    end)
    test('专项追击日志六次与单次事件采样硬上限，暂停不重复读取',function()
        local s,n,c,edge,target,a,out,reads=setup();s:begin(c,edge,target,'input')
        local before=reads();for i=1,100 do s:update(c)end;eq(reads(),before)
        for i=1,100 do s:event(c,'activate',a)end;eq(s.active.events,32)
        for i=1,81 do c.now=1+i*.1;s:update(c)end;eq(s.active,nil)
        for i=1,20 do s:begin(c,edge,target,'input')end;eq(s.count,6)
        eq(s.active.samples,0)
    end)
    test('专项追击日志结束保留半秒尾部，代次变化与死亡停止',function()
        local s,n,c,edge,target,a=setup();s:begin(c,edge,target,'input');s:event(c,'end',a)
        c.now=1.6;s:update(c);eq(s.active,nil)
        s:begin(c,edge,target,'input');s:event(c,'activate',a);a.ActivationCount=2;c.now=1.8;s:update(c);eq(s.active,nil)
        s:begin(c,edge,target,'input');c.alive=false;s:update(c);eq(s.active,nil)
    end)
    test('专项追击日志外来能力不读取实例字段，失效引用不访问成员',function()
        local s,n,c,edge,target,a=setup();s:begin(c,edge,target,'input')
        a.GetAvatarActorFromActorInfo=function()return target end
        a.GetPlayTimelineTask=function()error('foreign must not be read')end
        s:event(c,'activate',a);eq(s.active.events,0);eq(s.active.ability,nil)
        a.valid=false;a.GetClass=function()error('expired class must not be read')end
        s:event(c,'activate',a);eq(s.active.events,0);eq(s.failed,nil)
    end)
    test('专项追击日志读取异常明确标记，日志故障独立停用且不影响玩法',function()
        local s,n,c,edge,target,a,out=setup()
        c.pawn.GetVelocity=function()error('field unavailable')end
        s:begin(c,edge,target,'input');eq(s.failed,nil)
        eq(table.concat(out,'\n'):find('velocity=unreadable:',1,true)~=nil,true)
        n.log=function()error('sink failed')end
        eq(pcall(s.event,s,c,'activate',a),true);eq(s.active,nil);eq(s.failed,true)
        eq(a.bIsActive,true)
    end)
    test('追击正常结束后原生清空能力归属不永久停诊断，第二次仍完整采集',function()
        local s,n,c,edge,target,a,out,reads,task=setup()
        s:begin(c,edge,target,'input');s:event(c,'activate',a);s:event(c,'end',a)
        a.GetAvatarActorFromActorInfo=function()return nil end
        a.GetPlayTimelineTask=function()error('ended ability must not be read')end
        c.now=1.15;s:update(c)
        eq(s.failed,nil);eq(s.active~=nil,true)
        c.now=1.6;s:update(c);eq(s.active,nil)
        s:begin(c,edge,target,'input');eq(s.count,2);eq(s.active~=nil,true)
        a.GetAvatarActorFromActorInfo=function()return c.pawn end
        a.GetPlayTimelineTask=function()return task end
        a.ActivationCount=2;s:event(c,'activate',a)
        eq(s.active.activation,2);eq(s.active.events,1);eq(s.failed,nil)
    end)
    return rows,count
end
