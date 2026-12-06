return function(Layout,Hud,cfg)
    local results,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);results[#results+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    test('菜单位置按秒热读且损坏文件保留最后有效位置',function()
        local text,reads,errors='OffsetX=170\r\nOffsetY=969\r\nSlant=-45\r\n',0,0
        local layout=Layout.new(cfg,'fixture',function()errors=errors+1 end,function()reads=reads+1;return text end)
        layout:update(100);eq(layout.values.OffsetX,170);eq(layout.values.OffsetY,969);eq(layout.values.Slant,-45)
        text='OffsetX=171\nSlant=-40\n';layout:update(100.5);eq(reads,1);eq(layout.values.OffsetX,170)
        layout:update(101);eq(reads,2);eq(layout.values.OffsetX,171);eq(layout.values.OffsetY,cfg.hudOffsetY)
        for _,bad in ipairs({'OffsetX=NaN','Slant=-66','Slant=1','OffsetY=9999','OffsetX=1\nOffsetX=2','OffsetX=','broken',string.rep('a',4097)})do
            text=bad;layout:update(reads+101);eq(layout.values.OffsetX,171);eq(layout.values.Slant,-40)
        end
        eq(errors>0,true)
        text='OffsetX=172\n';layout:update(200);eq(layout.values.OffsetX,172)
        text=nil;layout:update(201);eq(layout.values.OffsetX,cfg.hudOffsetX);eq(layout.values.Slant,-45)
    end)
    test('菜单只修改界面字段且读取错误可恢复',function()
        local fail=false
        local layout=Layout.new(cfg,'fixture',function()end,function()
            if fail then error('fixture locked')end
            return '\239\187\191; menu\nOffsetX=160\ngoldMultiplier=999\nSlant=-30\n'
        end)
        local original=cfg.goldMultiplier
        layout:update(1);eq(layout.values.OffsetX,160);eq(layout.values.goldMultiplier,nil);eq(cfg.goldMultiplier,original)
        fail=true;layout:update(2);eq(layout.values.OffsetX,160)
        fail=false;layout:update(0);eq(layout.values.Slant,-30)
    end)
    test('势能HUD实时移动所有层和标签，保持同一控件及填充状态',function()
        local oldConstruct,oldFName,oldFlags,oldText=StaticConstructObject,FName,EObjectFlags,FText
        local ok,why=pcall(function()
            local objects={}
            local function widget(kind)
                local o={Font={},valid=true};objects[#objects+1]=o
                function o:RemoveFromParent()self.valid=false end
                function o:SetAnchors(v)self.anchors=v end
                function o:SetPosition(v)self.position=v end
                function o:SetSize(v)self.size=v end
                function o:SetRenderShear(v)self.shear=v end
                function o:SetColorAndOpacity(v)self.color=v end
                function o:SetShadowColorAndOpacity()end
                function o:SetShadowOffset()end
                function o:SetVisibility(v)self.visibility=v end
                function o:SetRenderOpacity(v)self.opacity=v end
                function o:SetText(v)self.text=v end
                function o:AddToPlayerScreen()return true end
                function o:AddChildToCanvas(child)local slot=widget('slot');child.slot=slot;return slot end
                return o
            end
            StaticConstructObject=function(class)return widget(class)end
            FName=function(s)return s end;FText=function(s)return s end;EObjectFlags={RF_Transient=1}
            local lib={Create=function()return widget('user')end}
            local N={find=function(path)return path:find('Default__',1,true)and lib or path end,
                valid=function(o)return type(o)=='table'and o.valid==true end,log=function()end}
            local live={values={OffsetX=158,OffsetY=970,Slant=-45},update=function()end}
            local visible=1
            local h=Hud.new(N,cfg,{read=function()return visible,'fixture'end},{},{new=function()return live end})
            local c={alive=true,scope='world',pc={},now=1}
            local s={mode='purple',energy=150,charge=0,redOffer=function()end,blueOffer=function()end,goldHeld=function()return false end}
            h:update(c,s)
            local root=h.widget;local total=#objects;local size=h.segments[2].fill.slot.size.X
            local x=h.segments[1].base.slot.position.X
            local labelX=h.labelSlot.position.X
            eq(h.segments[1].base.widget.shear.X,-45)
            live.values={OffsetX=160,OffsetY=971,Slant=-40};h:update(c,s)
            eq(h.widget,root);eq(#objects,total);eq(h.segments[1].base.slot.position.X,x+2)
            eq(h.labelSlot.position.X,labelX+2);eq(h.segments[2].fill.slot.size.X,size)
            eq(h.segments[3].gold.widget.shear.X,-40);eq(h.segments[1].base.slot.position.Y,971-1080)
            visible=0;h:update(c,s);eq(h.widget.opacity,0);eq(h.widget.visibility,2)
            c.scope='other';visible=1;h:update(c,s)
            eq(h.widget~=root,true);eq(h.segments[1].base.slot.position.X,160)
            c.alive=false;h:update(c,s);eq(h.widget,nil)
        end)
        StaticConstructObject,FName,EObjectFlags,FText=oldConstruct,oldFName,oldFlags,oldText
        assert(ok,why)
    end)
    return results,count
end
