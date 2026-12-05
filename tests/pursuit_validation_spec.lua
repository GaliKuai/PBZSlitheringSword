return function(V,C,B,cfg)
    local results={};local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);results[#results+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local c={scope='world',now=1,alive=true};local target={};local n={log=function()end,path=function()return 'Target'end,
            ref=function(x)return x end,lockedTarget=function()return target end,profile=function()return {id='Martial'},true end,
            validTarget=function()return true end}
        n.activate=function(_,t,e,done)n.done=done;return 'pending'end
        return V.new(n,C,B,cfg),n,c
    end
    test('验收仅使用合成能量，确认正常追击完成后扣一格',function()
        local d,n,c=setup();eq(d:request(c),true);eq(d.last.core.energy,200);eq(d.last.core.mode,'purple')
        eq(d:request(c),false);n.done('started',true);eq(d.last.core.mode,'pursuit');eq(d.last.core.energy,200)
        n.done(true,true,'native completed');eq(d.last.core.energy,100);eq(d.active,nil)
        eq(d.last.core.protected,false)
    end)
    test('未锁定目标或装备未知，不发起原生调用',function()
        local d,n,c=setup();n.lockedTarget=function()end;eq(d:request(c),false);eq(n.done,nil)
        d,n,c=setup();n.profile=function()return nil,false,'unresolved'end;eq(d:request(c),false);eq(n.done,nil)
        c.alive=false;eq(d:request(c),false)
    end)
    test('激活失败与原生取消都不消费合成能量',function()
        local d,n,c=setup();n.activate=function()return false end;eq(d:request(c),false);eq(d.last.core.energy,200);eq(d.active,nil)
        d,n,c=setup();d:request(c);n.done('started',true);n.done(false,false,'cancelled')
        eq(d.last.core.energy,200);eq(d.active,nil)
    end)
    return results,count
end
