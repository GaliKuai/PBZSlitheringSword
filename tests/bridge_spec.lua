return function(C,B,cfg)
    local results={};local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);results[#results+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local core=C.new(cfg)
        local n={restore=function()end,stance=function()end,effects=function()end,hud=function()end,
            counterReady=function()return true end,usableEdge=function()return 'martial',true end,
            interrupt=function()end,validTarget=function()return true end,damageReady=function()return true end,damage=function()end}
        local b=B.new(core,n);local c={scope='world1',now=1,alive=true,softSword=true,weapon='SlitheringSword'};b:tick(c);core.energy=300
        return b,core,n,c
    end
    local function open(b,c)
        b:counterBegin(c,'native ability','cast1');b:perfectCounter(c,'cast1','target');b:counterEnd(c,'cast1',false)
    end
    test('同步完成回调等待激活确认后只扣一次',function()
        local b,s,n,c=setup();open(b,c)
        n.activate=function(_,t,edge,done)eq(edge,'martial');done(true,true);return true end
        eq(b:choice(c,'pursuit'),true);eq(s.energy,200);eq(s.mode,'purple');eq(next(b.pending),nil)
    end)
    test('原生拒绝激活不扣费不延长窗口',function()
        local b,s,n,c=setup();open(b,c);local deadline=s.window.untilTime
        n.activate=function()return false end;eq(b:choice(c,'red'),false);eq(s.energy,300);eq(s.window.untilTime,deadline);eq(next(b.pending),nil)
    end)
    test('装备能力未知不得当无武装发补偿',function()
        local b,s,n,c=setup();n.usableEdge=function()return nil,false end
        b:counterBegin(c,'native ability','cast1');eq(b:perfectCounter(c,'cast1','target'),false);eq(s.protected,false)
        b:counterEnd(c,'cast1',false);eq(s.energy,300);eq(s.window,nil)
    end)
    test('换世界后的迟到原生完成回调无效',function()
        local b,s,n,c=setup();open(b,c);local done
        n.activate=function(_,t,e,callback)done=callback;return true end;b:choice(c,'pursuit')
        c.scope='world2';b:tick(c);s.energy=300;done(true,true);eq(s.energy,300);eq(s.mode,'purple')
    end)
    test('伤害归属不匹配与零伤害不扣金色',function()
        local b,s,n,c=setup();s.mode='gold';s.goldUntil=11;s.goldLeft=3
        b:damageBegin(c,'segment','Tang',true);eq(b:damageEnd(c,'segment',0),false);eq(s.goldLeft,3)
        eq(b:damageEnd({scope='other'},'segment',100),false);eq(s.goldLeft,3)
        eq(b:damageEnd(c,'segment',100),true);eq(s.goldLeft,2);b:segmentEnd(c,'segment');eq(s.groupCount,0)
    end)
    return results,count
end
