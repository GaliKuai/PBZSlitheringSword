return function(Trace)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local function setup()
        local function obj(name,t)local o=t or{};o.name=name;return o end
        local logs={};local reads=0
        local a=obj('ability',{bIsActive=true,ActivationCount=1})
        local m=obj('private montage')
        local anim=obj('anim',{GetCurrentActiveMontage=function()reads=reads+1;return m end,Montage_GetPosition=function()return .2 end})
        local c={scope='world',alive=true,now=1,pawn={Mesh=obj('mesh',{GetAnimInstance=function()return anim end})},
            asc={LocalAnimMontageInfo={AnimatingAbility=a,AnimMontage=m}}}
        local n={valid=function(o)return type(o)=='table'and o.name~=nil and not o.invalid end,
            path=function(o)eq(o.invalid,nil);return o.name end,object=function(o)return o end,
            resolve=function(o)return o and not o.invalid and o or nil end,sameRef=function(x,y)return x==y end,
            log=function(s)logs[#logs+1]=s end}
        local stance={diagnoseDodge=function()return c.layer or'locked=true layer=false'end}
        local s=Trace.new(n,stance)
        local function present()s:presented(c,{ability=a,activation=a.ActivationCount,patch={replacement=m}})end
        return s,c,a,m,anim,logs,function()return reads end,present
    end
    test('无动作空闲不读取，已命中时间线直接观察，不依赖完闪回调才能记录交接',function()
        local s,c,a,m,anim,logs,reads,present=setup()
        for i=1,100 do s:update(c)end;eq(reads(),0);eq(#logs,0)
        s:evaded(c,a,false);eq(#logs,0)
        present();eq(#logs,1);eq(logs[1]:find('timeline_pre',1,true)~=nil,true)
        c.now=1.05;s:update(c);eq(#logs,1)
        a.bIsActive=false;c.layer='locked=true layer=true';c.now=1.1;s:ended(c,a,1);eq(#logs,2)
        eq(logs[2]:find('native_end',1,true)~=nil,true)
        c.now=1.2;s:update(c);eq(#logs,2)
        c.now=5;s:update(c);local n=reads();s:evaded(c,a,true);eq(#logs,2);eq(reads(),n)
        eq(a.bIsActive,false);eq(c.asc.LocalAnimMontageInfo.AnimMontage,m)
    end)
    test('完闪回调可作为额外标记，重复回调不重开观察额度',function()
        local s,c,a,m,anim,logs,reads,present=setup();present()
        s:evaded(c,a,true);eq(#logs,2);eq(s.episodes,1)
        eq(logs[2]:find('perfect_result',1,true)~=nil,true)
        s:evaded(c,a,true);eq(#logs,2);eq(s.episodes,1)
    end)
    test('失效对象零成员读取，观察异常一次停止且不抛到玩法',function()
        local s,c,a,m,anim,logs,reads,present=setup();local unsafe=0
        local invalid=setmetatable({name='invalid',invalid=true},{__index=function()unsafe=unsafe+1;error('native access')end})
        c.asc.LocalAnimMontageInfo.AnimatingAbility=invalid
        anim.GetCurrentActiveMontage=function()return invalid end
        present();eq(unsafe,0);eq(#logs,1)
        anim.GetCurrentActiveMontage=function()error('native read refused')end
        eq(pcall(s.update,s,c),true);eq(s.record,nil);eq(#logs,2)
        s:update(c);eq(#logs,2);eq(a.bIsActive,true)
    end)
    test('换世界死亡旧代次或失效能力停止观察，不跨场景读取',function()
        for _,kind in ipairs({'scope','dead','generation','invalid','clock'})do
            local s,c,a,m,anim,logs,reads,present=setup();present()
            local n=reads()
            if kind=='scope'then c.scope='new'elseif kind=='dead'then c.alive=false
            elseif kind=='generation'then a.ActivationCount=2 elseif kind=='invalid'then a.invalid=true else c.now=0 end
            s:update(c);eq(s.record,nil);eq(reads(),n)
        end
    end)
    test('每次最多64采样全局最多8次闪身且重置不重开额度',function()
        local s,c,a,m,anim,logs,reads=setup()
        for i=1,10 do
            a.ActivationCount=i;c.now=i*10
            s:presented(c,{ability=a,activation=i,patch={replacement=m}})
            for j=1,80 do c.now=i*10+j*.01;s:update(c)end
            s:reset()
        end
        eq(s.episodes,8);eq(reads(),8*64);eq(#logs,8)
    end)
    return rows,count
end
