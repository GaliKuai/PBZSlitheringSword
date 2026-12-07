return function(Colors,Hud,cfg,Ink)
    local results,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function near(a,b)count=count+1;assert(math.abs(a-b)<.000000001,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);results[#results+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    test('颜色热读校验通道且拒绝损坏文件并保留上次有效颜色',function()
        local text,reads,errors='ColorFormat=1\npurpleR=70\nlabelA=80\nOffsetX=999\n',0,0
        local palette=Colors.new('fixture',function()errors=errors+1 end,function()reads=reads+1;return text end)
        palette:update(100);eq(palette.values.purple.R,.7);eq(palette.values.label.A,.8);eq(palette.values.OffsetX,nil)
        local previous=palette.values
        text='ColorFormat=1\npurpleR=71';palette:update(100.5);eq(reads,1);eq(palette.values,previous)
        palette:update(101);eq(palette.values.purple.R,.71);eq(palette.values.label.A,1)
        for i,bad in ipairs({'purpleR=NaN','ColorFormat=1\npurpleR=101','purpleR=-1','purpleR=1\npurpleR=2','labelA=','broken',string.rep('x',8193)})do
            text=bad;palette:update(102+i);eq(palette.values.purple.R,.71)
        end
        eq(errors>0,true)
        text=nil;palette:update(120);near(palette.values.purple.R,((212/255+.055)/1.055)^2.4)
        text='\239\187\191; defaults\r\nqteGlyphA=0\r\nGlowOpacity=50\r\n';palette:update(121)
        eq(palette.values.qteGlyph.A,0);eq(palette.values.GlowOpacity,50)
    end)
    test('颜色读取错误恢复并且缺省颜色保持原有外观',function()
        local fail=false
        local palette=Colors.new('fixture',function()end,function()if fail then error('locked')end;return 'ColorFormat=1\ngoldR=90' end)
        eq(palette.values.gold.R,1);eq(palette.values.outline.A,.95);near(palette.values.base.G,((56/255+.055)/1.055)^2.4)
        palette:update(1);eq(palette.values.gold.R,.9)
        fail=true;palette:update(2);eq(palette.values.gold.R,.9)
        fail=false;palette:update(0);eq(palette.values.gold.R,.9)
    end)
    test('标准RGB支持画图255通道并转换sRGB，透明度继续按百分比',function()
        local text='ColorFormat=2\npurpleR=91\npurpleG=57\npurpleB=145\npurpleA=50\nqteGlyphR=255\nqteGlyphG=0\nqteGlyphB=10\n'
        local palette=Colors.new('fixture',function()end,function()return text end)
        palette:update(1)
        near(palette.values.purple.R,((91/255+.055)/1.055)^2.4)
        near(palette.values.purple.G,((57/255+.055)/1.055)^2.4)
        near(palette.values.purple.B,((145/255+.055)/1.055)^2.4)
        eq(palette.values.purple.A,.5);eq(palette.values.qteGlyph.R,1);eq(palette.values.qteGlyph.G,0)
        near(palette.values.qteGlyph.B,10/255/12.92)
        for i,bad in ipairs({'ColorFormat=2\npurpleR=256','ColorFormat=2\npurpleA=101','ColorFormat=3','ColorFormat=2\nColorFormat=2'})do
            text=bad;palette:update(i+1);eq(palette.values.purple.A,.5);eq(palette.values.qteGlyph.R,1)
        end
        text='ColorFormat=2\npurpleR=0\npurpleA=0';palette:update(10)
        eq(palette.values.purple.R,0);eq(palette.values.purple.A,0)
        text='purpleR=91\npurpleG=57\npurpleB=145';palette:update(11)
        near(palette.values.purple.R,((91/255+.055)/1.055)^2.4)
        near(palette.values.purple.B,((145/255+.055)/1.055)^2.4)
    end)
    test('烟墨大小热读独立校验且兼容旧颜色文件和小数整数写法',function()
        local text='InkSpread=5.0\nInkThickness=4\npurpleR=91'
        local palette=Colors.new('fixture',function()end,function()return text end)
        eq(palette.values.InkSpread,3);eq(palette.values.InkThickness,2)
        palette:update(0);eq(palette.values.InkSpread,5);eq(palette.values.InkThickness,4)
        for i,bad in ipairs({'InkSpread=0','InkSpread=6','InkThickness=0','InkThickness=5','InkSpread=1.5','InkThickness=2.1','InkSpread=2\nInkSpread=3'})do
            text=bad;palette:update(i);eq(palette.values.InkSpread,5);eq(palette.values.InkThickness,4)
        end
        text='ColorFormat=1\npurpleR=70';palette:update(20)
        eq(palette.values.InkSpread,3);eq(palette.values.InkThickness,2);eq(palette.values.purple.R,.7)
    end)
    test('固定位置不接受旧动态键且颜色热更保持控件填充与显隐',function()
        local oldConstruct,oldFName,oldFlags,oldText=StaticConstructObject,FName,EObjectFlags,FText
        local ok,why=pcall(function()
            local objects={}
            local function widget(kind)
                local o={Font={},valid=true};objects[#objects+1]=o
                function o:RemoveFromParent()self.valid=false end
                function o:SetAnchors(v)self.anchors=v end
                function o:SetPosition(v)self.position=v end
                function o:SetSize(v)self.size=v end
                function o:SetZOrder(v)self.z=v end
                function o:SetClipping(v)self.clipping=v end
                function o:SetBrushFromTexture(texture,match)self.texture=texture;self.matchSize=match end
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
            local imports=0
            local lib={Create=function()return widget('user')end,
                ImportFileAsTexture2D=function()imports=imports+1;return {valid=true}end}
            local N={find=function(path)return path:find('Default__',1,true)and lib or path end,
                valid=function(o)return type(o)=='table'and o.valid==true end,log=function()end}
            local live=Colors.new('fixture',function()end,function()return 'OffsetX=999\nOffsetY=1\nSlant=0' end)
            local visible=1
            local h=Hud.new(N,cfg,{read=function()return visible,'fixture'end},{},live,Ink)
            local c={alive=true,scope='world',pc={},now=1}
            local s={mode='purple',energy=150,charge=0,redOffer=function()end,blueOffer=function()end,goldHeld=function()return false end}
            h:update(c,s)
            local root=h.widget;local total=#objects;local size=h.segments[2].fill.slot.size.X
            local x=h.segments[1].base.slot.position.X
            local labelX=h.labelSlot.position.X
            eq(h.segments[1].base.widget.shear.X,-45);eq(x,152)
            live.update=function()end
            live.values=Colors.new('fixture',function()end).values
            live.values.purple={R=.1,G=.2,B=.3,A=.4}
            live.values.outline={R=.2,G=.3,B=.4,A=.5}
            h:update(c,s)
            eq(h.widget,root);eq(#objects,total);eq(h.segments[1].base.slot.position.X,x)
            eq(h.labelSlot.position.X,labelX);eq(h.segments[2].fill.slot.size.X,size)
            eq(h.segments[1].fill.widget.color.R,.1);eq(h.segments[1].fill.widget.opacity,.4)
            eq(h.segments[1].outline.images[1].color.R,.2);eq(h.segments[1].outline.widget.opacity,.5)
            eq(h.segments[3].gold.widget.shear.X,-45);eq(h.segments[1].base.slot.position.Y,970-1080)
            for _,alpha in ipairs({0,.5,1})do
                for key,color in pairs(live.values)do
                    if type(color)=='table'then color.A=alpha end
                end
                h.lastColors=nil;h:update(c,s)
                for _,name in ipairs({'outline','base','fill','gold'})do
                    local layer=h.segments[1][name]
                    eq(layer.widget.opacity,alpha)
                    for _,image in ipairs(layer.images)do eq(image.color.A,1)end
                end
                eq(h.label.opacity,alpha);eq(h.shadow.opacity,alpha)
                eq(h.label.color.SpecifiedColor.A,1);eq(h.shadow.color.SpecifiedColor.A,1)
                eq(h.segments[1].fill.widget.color.R,.1)
            end
            eq(#h.segments[1].outline.images,4)
            local border=h.segments[1].outline
            for _,edge in ipairs(border.images)do
                eq(edge.slot.size.X==1 or edge.slot.size.Y==1,true)
            end
            local offer={}
            s.redOffer=function()return offer end
            live.values.choiceFill.A=0;live.values.choiceGlow.A=.5
            h:update(c,s)
            eq(h.segments[1].fill.widget.opacity,live.values.purple.A)
            eq(h.segments[1].glow.widget.opacity,0)
            eq(h.segments[1].fill.widget.color.R,live.values.purple.R)
            eq(h.segments[1].ink.widget.opacity,0)
            local ink=h.segments[1].ink
            local objectsAtReady=#objects
            eq(#ink.images,16);eq(imports,16)
            eq(ink.slot.position.X,152-21);eq(ink.slot.position.Y,970-1080-21)
            eq(ink.slot.z>h.segments[1].fill.slot.z,true)
            eq(ink.widget.clipping,0)
            local inkAtStart=ink.active
            eq(ink.images[1].color.R,live.values.choiceGlow.R)
            eq(ink.images[1].color.G,live.values.choiceGlow.G)
            eq(ink.images[1].color.B,live.values.choiceGlow.B)
            c.now=c.now+.35;h:update(c,s)
            eq(ink.active~=inkAtStart,true)
            local pausedIndex,pausedOpacity=ink.active,ink.frames[ink.active].opacity
            h:update(c,s);eq(ink.active,pausedIndex);eq(ink.frames[ink.active].opacity,pausedOpacity)
            eq(#objects,objectsAtReady);eq(imports,16)
            live.values.choiceFill.A=1;h:update(c,s)
            local difference=math.abs(h.segments[1].fill.widget.color.R-live.values.purple.R)
            eq(difference>0 and difference<=.08,true)
            local oldOpacity=ink.frames[ink.active].opacity
            h.lastColors=nil;h:update(c,s)
            eq(ink.frames[ink.active].opacity,oldOpacity)
            live.values.choiceGlow.A=0;h:update(c,s);eq(ink.widget.opacity,0)
            live.values.choiceGlow.A=.5
            s.redOffer=function()end;h:update(c,s)
            eq(ink.widget.opacity>0,true);eq(h.readyAt,nil)
            c.now=c.now+.31;h:update(c,s);eq(ink.widget.opacity,0)
            s.blueOffer=function()return offer end;h:update(c,s)
            eq(ink.widget.opacity,0)
            c.now=c.now+.25;h:update(c,s);eq(ink.widget.opacity>0,true)
            s.redOffer=function()end;s.mode='gold';live.values.GlowOpacity=50
            h:update(c,s);eq(h.segments[1].glow.widget.opacity,.5)
            eq(ink.widget.opacity>0,true);eq(h.readyAt,nil)
            c.now=c.now+.31;h:update(c,s);eq(ink.widget.opacity,0)
            s.blueOffer=function()end;s.mode='red';s.charge=.99
            s.goldHeld=function()return true end
            c.now=c.now+.3;h:update(c,s);eq(ink.widget.opacity,0)
            s.charge=1;h:update(c,s);eq(ink.widget.opacity,0)
            eq(h.label.text,'松开防御 · 转金')
            c.now=c.now+.25;h:update(c,s);eq(ink.widget.opacity>0,true)
            eq(h.segments[1].fill.widget.color.R,live.values.red.R)
            s.mode='gold';s.goldHeld=function()return false end
            h:update(c,s);eq(ink.widget.opacity>0,true)
            c.now=c.now+.31;h:update(c,s);eq(ink.widget.opacity,0)
            s.charge=0;s.blueOffer=function()return offer end
            s.mode='purple';c.now=20;h:update(c,s)
            c.now=1;h:update(c,s);eq(h.readyAt,1)
            eq(h.shadow.text,h.label.text)
            live.values.InkSpread=4;live.values.InkThickness=3
            for index=1,16 do h:update(c,s)end
            eq(h.inkEffect.currentKey,'4x3')
            eq(h.segments[1].base.slot.position.X,152)
            eq(h.segments[1].ink.slot.position.X,152-28)
            eq(h.segments[1].ink.slot.size.Y,cfg.hudHeight+56)
            live.values.InkSpread=3;live.values.InkThickness=2
            for index=1,16 do h:update(c,s)end
            visible=0;h:update(c,s);eq(h.widget.opacity,0);eq(h.widget.visibility,2)
            c.scope='other';visible=1;h:update(c,s)
            eq(h.widget~=root,true);eq(h.segments[1].base.slot.position.X,152)
            c.alive=false;h:update(c,s);eq(h.widget,nil)
        end)
        StaticConstructObject,FName,EObjectFlags,FText=oldConstruct,oldFName,oldFlags,oldText
        assert(ok,why)
    end)
    return results,count
end
