return function(V)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local id=0
        local function widget(parent,alpha,visibility)
            id=id+1;local address=id
            return {parent=parent,alpha=alpha or 1,visibility=visibility or 0,
                IsValid=function()return true end,GetAddress=function()return address end,
                GetParent=function(self)return self.parent end,
                GetRenderOpacity=function(self)return self.alpha end,
                GetVisibility=function(self)return self.visibility end}
        end
        local pc=widget();local root=widget();local panel=widget(root);local bar=widget(panel)
        local layout=widget();layout.WB_PlayerHPBar_82=bar;layout.GetOwningPlayer=function()return pc end
        local n={valid=function(o)return type(o)=='table'and type(o.IsValid)=='function'and o:IsValid()end}
        n.find=function(path)eq(path,'/Script/ProjectPBZ.Default__PBZHUDLayout');return {IsValid=function()return true end,
            GetHUDLayout=function(_,pawn)eq(pawn,'pawn');return layout end}end
        return n,{pawn='pawn',pc=pc,alive=true},layout,bar,panel,root,widget
    end
    test('HUD淡出透明度与恢复逐级继承，不另起隐藏计时',function()
        local n,c,l,b,p,r=setup();eq(V.read(n,c),1)
        p.alpha=.5;l.alpha=.5;b.alpha=.5;eq(V.read(n,c),.125)
        r.alpha=0;eq(V.read(n,c),0);r.alpha=1;p.alpha=1;l.alpha=1;b.alpha=1;eq(V.read(n,c),1)
    end)
    test('原生父级Hidden或Collapsed时隐藏，非交互可见模式仍显示',function()
        local n,c,l,b,p=setup()
        for _,v in ipairs({1,2})do p.visibility=v;eq(V.read(n,c),0)end
        for _,v in ipairs({0,3,4})do p.visibility=v;eq(V.read(n,c),1)end
        b.visibility=2;eq(V.read(n,c),0)
    end)
    test('布局消失、字段未就绪或本地玩家不符时隐藏并可重试',function()
        local n,c,l,b,p,r,w=setup();l.WB_PlayerHPBar_82=nil;eq(V.read(n,c),0)
        l.WB_PlayerHPBar_82=b;l.GetOwningPlayer=function()return w()end;eq(V.read(n,c),0)
        l.GetOwningPlayer=function()return c.pc end;eq(V.read(n,c),1)
        n.find=function()return nil end;eq(V.read(n,c),0)
    end)
    test('死亡及上下文失效不会读取原生布局',function()
        local n,c=setup();n.find=function()error('must not query')end
        eq(V.read(n,nil),0);c.alive=false;eq(V.read(n,c),0)
    end)
    test('同一布局不重复乘透明度，异常父链有界退出',function()
        local n,c,l,b,p,r=setup();r.parent=l;l.alpha=.5;eq(V.read(n,c),.5)
        l.parent=b;eq(V.read(n,c),0)
    end)
    return rows,count
end
