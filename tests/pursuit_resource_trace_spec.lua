return function(Trace)
    local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local c={scope='player',alive=true,now=1,pawn={value=6},asc={}}
    c.pawn.AttributeSetBase={SpiritShadow={}}
    setmetatable(c.pawn.AttributeSetBase.SpiritShadow,{__index=function()return c.pawn.value end})
    local output,hooks,reads={},{},0
    local n={context=function()reads=reads+1;return c end,
        log=function(message)output[#output+1]=message end,
        valid=function(o)return o~=nil end,ref=function(o)return o end,
        sameRef=function(a,b)return a==b end,object=function(o)return o end,
        unwrap=function(o)return o end,text=function(o)return o end,path=function(o)return o end,
        find=function()return {GetFunctionFlags=function()return 0x400 end}end}
    RegisterHook=function(path,pre,post)hooks.pre=pre;hooks.post=post end
    local s=Trace.new(n)
    eq(s:install(),true);eq(s:install(),true)
    hooks.pre(nil,c.pawn,{AttributeName='SpiritShadow'},0,-1);hooks.post()
    eq(#output,0);eq(reads,0)
    s:input(c,'accepted','fixture')
    hooks.pre(nil,c.pawn,{AttributeName='SpiritShadow'},0,-1)
    hooks.pre(nil,{}, {AttributeName='SpiritShadow'},0,-2);hooks.post()
    c.pawn.value=5;hooks.post()
    eq(output[2]:find('modify_pre',1,true)~=nil,true)
    eq(output[3]:find('before=6 after=5',1,true)~=nil,true)
    eq(#s.attributeStack,0)
    local ability={GetClass=function()return 'ordinary fist'end,
        GetAvatarActorFromActorInfo=function()return c.pawn end,ActivationCount=2}
    s:timeline(ability);eq(s.lastTimeline,'ordinary fist')
    s:update(c);eq(output[#output]:find('after=5',1,true)~=nil,true)
    s:ended(c,{serial=1,spiritBefore=6},true)
    eq(output[#output]:find('cancelled=true before=6 after=5',1,true)~=nil,true)
    c.now=2
    local before=#output
    hooks.pre(nil,c.pawn,{AttributeName='Shachi'},0,-1);hooks.post()
    eq(#output,before)
    for _=1,120 do s:input(c,'gate','fixture')end
    eq(#output,80)
    c.now=14;s:update(c);eq(s.active,nil)
    s:input(c,'accepted','second');eq(s.attempts,2)
    c.scope='other';s:update(c);eq(s.active,nil)
    s:input(c,'accepted','third');c.alive=false;s:update(c);eq(s.active,nil)
    c.alive=true;s:input(c,'accepted','fourth');c.now=1;s:update(c);eq(s.active,nil)
    s:input(c,'accepted','fifth');eq(s.active,nil);eq(s.attempts,4)
    return {{name='追击扣费诊断只读并隔离外来属性、嵌套调用与生命周期且限制事件次数',passed=true}},count
end
