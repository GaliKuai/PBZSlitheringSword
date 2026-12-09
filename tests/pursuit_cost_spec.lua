return function(Cost)
    local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local c={alive=true,scope='world',now=10,pawn={}}
    local hooks,logs={},{}
    local reads=0
    local n={ref=function(o)return o end,sameRef=function(a,b)return a==b end,
        object=function(o)return o end,text=function(o)return o end,
        context=function()reads=reads+1;return c end,
        unwrap=function(o)if type(o)=='table'and o.get then return o:get()end;return o end,
        log=function(message)logs[#logs+1]=message end,
        find=function()return {GetFunctionFlags=function()return 0x400 end}end}
    local installed=0
    RegisterHook=function(_,pre)hooks.pre=pre;installed=installed+1 end
    local s=Cost.new(n);eq(s:install(),true);eq(s:install(),true);eq(installed,1)
    local function debit(value,attribute,actor,op)
        local param={value=value,set=function(self,v)self.value=v end,get=function(self)return self.value end}
        hooks.pre(nil,actor or c.pawn,{AttributeName=attribute or 'SpiritShadow'},op or 0,param)
        return param.value
    end
    eq(debit(-1),-1);eq(reads,0)
    local lease=s:begin(c)
    eq(debit(-1),0);eq(debit(-2),0)
    eq(debit(1),1);eq(debit(0),0);eq(debit(-1,'Shachi'),-1)
    eq(debit(-1,'SpiritShadow',{}),-1);eq(debit(-1,nil,nil,1),-1)
    eq(debit(-math.huge),-math.huge)
    c.now=10.3;eq(debit(-1),0)
    c.now=10.30001;eq(debit(-1),-1);eq(s.lease,nil)
    c.now=20;s:begin(c);c.now=20.25
    local newer,previous=s:begin(c)
    s:rollback(lease,nil);eq(s.lease,newer)
    s:rollback(newer,previous);eq(s.lease,previous)
    c.now=20.6;eq(debit(-1),-1)
    for _,reason in ipairs({'death','scope','pawn','clock'})do
        c.alive=true;c.scope='world';c.now=30;c.pawn={}
        s:begin(c)
        if reason=='death'then c.alive=false
        elseif reason=='scope'then c.scope='other'
        elseif reason=='pawn'then c.pawn={}
        else c.now=29 end
        eq(debit(-1),-1);eq(s.lease,nil)
    end
    c.alive=true;c.now=40;s:begin(c)
    hooks.pre(nil,c.pawn,{AttributeName='SpiritShadow'},0,{get=function()return -1 end,set=function()error('fixture denied')end})
    eq(logs[#logs]:find('fixture denied',1,true)~=nil,true)
    for i=1,8 do c.now=40+i;s:begin(c);eq(debit(-1),0)end
    return {{name='追击0.3秒免暗源费用限定本地玩家、边界、操作类型及生命周期且可连续使用',passed=true}},count
end
