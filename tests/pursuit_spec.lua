return function(P,C,B,cfg)
    local results={};local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);results[#results+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local c={scope='world',now=1,alive=true,softSword=true,weapon='SlitheringSword'}
        local edge={scope='world'};local actor={};local ability={};local finished={}
        local N={resolve=function(r)return r end,equipped=function()return true end,validTarget=function()return true end,
            ref=function(a)return a end,sameRef=function(a,b)return a==b end,matches=function(_,a,info,r)return a==ability and info.target==r.target end,
            release=function(r)r.released=true end,cancelOwned=function()end,dispatch=function()end}
        local p=P.new(N);local token={kind='pursuit',target=actor};local info={target=actor,activation=2}
        local done=function(...)finished[#finished+1]={...}end
        return p,N,c,edge,token,ability,info,finished,done
    end
    test('void播放返回不代表激活，非取消结束才完成',function()
        local p,n,c,e,t,a,i,f,done=setup();eq(p:request(c,t,e,done),'pending');eq(#f,0)
        eq(p:activated(c,a,i),true);eq(f[1][1],'started');eq(p:ended(c,a,i,false),true);eq(f[2][1],true)
        eq(p:ended(c,a,i,false),false);eq(#f,2)
    end)
    test('错误目标或对象、施放代次不可结算',function()
        local p,n,c,e,t,a,i,f,done=setup();p:request(c,t,e,done)
        eq(p:activated(c,{},i),false);eq(p:activated(c,a,{target={},activation=2}),false)
        p:activated(c,a,i);eq(p:ended(c,a,{target=t.target,activation=3},false),false);eq(#f,1)
        p:ended(c,a,i,true);eq(f[2][1],false);eq(f[2][4],true)
    end)
    test('结束记录仅接收已确认实例代次，记录异常保留原取消结算',function()
        local p,n,c,e,t,a,i,f,done=setup();local ends=0
        n.ended=function(ctx,r,cancelled)
            ends=ends+1;eq(ctx,c);eq(r.activation,2);eq(cancelled,true)
            error('optional end record unavailable')
        end
        p:request(c,t,e,done);p:activated(c,a,i)
        eq(p:ended(c,{},i,true),false)
        eq(p:ended(c,a,{activation=3},true),false);eq(ends,0)
        eq(p:ended(c,a,i,true),true);eq(ends,1)
        eq(f[2][1],false);eq(f[2][4],true);eq(p.pending,nil)
    end)
    test('激活前目标死亡无敌超距、装备变化均不提交',function()
        for _,reason in ipairs({'dead','invulnerable','range','equipment'})do
            local p,n,c,e,t,a,i,f,done=setup()
            if reason=='equipment'then n.equipped=function()return false end else n.validTarget=function()return false end end
            eq(p:request(c,t,e,done),false);eq(p.pending,nil);eq(#f,0)
        end
    end)
    test('调用抛错取消预约，不等待计时器冒充完成',function()
        local p,n,c,e,t,a,i,f,done=setup();n.dispatch=function()error('native rejected')end
        eq(p:request(c,t,e,done),false);eq(f[1][1],false);eq(p.pending,nil)
    end)
    test('确认超时释放，完成超时只取消自身施放',function()
        local p,n,c,e,t,a,i,f,done=setup();p:request(c,t,e,done);c.now=2;p:update(c);eq(f[1][1],false);eq(p.pending,nil)
        p,n,c,e,t,a,i,f,done=setup();local cancels=0;n.cancelOwned=function(ctx,r)
            eq(r.activation,2);cancels=cancels+1
            eq(p:ended(ctx,a,i,true),true)
        end
        p:request(c,t,e,done);p:activated(c,a,i);c.now=32;p:update(c);eq(cancels,1);eq(f[2][1],false);eq(f[2][4],nil)
        eq(f[2][3],'completion timeout');eq(#f,2)
    end)
    test('死亡换世界释放，迟到回调不能影响新事务',function()
        local p,n,c,e,t,a,i,f,done=setup();p:request(c,t,e,done);c.scope='world2';p:update(c)
        eq(f[1][1],false);eq(p:activated(c,a,i),false);eq(p.pending,nil)
    end)
    test('已确认施放的结束不依赖蓝图清理后的目标字段',function()
        local p,n,c,e,t,a,i,f,done=setup();p:request(c,t,e,done);p:activated(c,a,i)
        eq(p:ended(c,a,{activation=2},false),true);eq(f[2][1],true)
        p,n,c,e,t,a,i,f,done=setup();n.completed=function()return false end
        p:request(c,t,e,done);p:activated(c,a,i);p:ended(c,a,{activation=2},false);eq(f[2][1],false)
    end)
    test('桥接异步激活与结束，期间不提前扣费',function()
        local p,n,c,e,t,a,i,f,done=setup();local core=C.new(cfg);core.scope=c.scope;core.now=1;core.energy=300
        local native={restore=function()end,effects=function()end,counterReady=function()return true end,
            usableEdge=function()return e,true end,interrupt=function()end,validTarget=function()return true end,
            activate=function(cc,tt,ee,dd)return p:request(cc,tt,ee,dd)end}
        local b=B.new(core,native);b.scope=c.scope;b:counterBegin(c,{},'cast');b:perfectCounter(c,'cast',t.target);b:counterEnd(c,'cast',false)
        eq(b:choice(c,'pursuit'),true);eq(core.energy,300);eq(core.mode,'purple')
        p:activated(c,a,i);eq(core.mode,'pursuit');eq(core.energy,300)
        p:ended(c,a,i,false);eq(core.mode,'purple');eq(core.energy,200)
    end)
    test('同步激活并结束的两个回执顺序保留',function()
        local p,n,c,e,t,a,i,f,done=setup();local core=C.new(cfg);core.scope=c.scope;core.now=1;core.energy=200
        local native={restore=function()end,effects=function()end,counterReady=function()return true end,
            usableEdge=function()return e,true end,interrupt=function()end,validTarget=function()return true end}
        n.dispatch=function()p:activated(c,a,i);p:ended(c,a,i,false)end
        native.activate=function(cc,tt,ee,dd)return p:request(cc,tt,ee,dd)end
        local b=B.new(core,native);b.scope=c.scope;b:counterBegin(c,{},'cast');b:perfectCounter(c,'cast',t.target);b:counterEnd(c,'cast',false)
        eq(b:choice(c,'pursuit'),true);eq(core.energy,100);eq(core.mode,'purple');eq(next(b.pending),nil)
    end)
    return results,count
end
