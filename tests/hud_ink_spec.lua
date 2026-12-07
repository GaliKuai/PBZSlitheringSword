return function(Ink)
    local results,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);results[#results+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local function fixture(failAt,missingLib)
        local imports,objects,logs={},{},{}
        local function make(kind,tree,name)
            local o={valid=true,children={},name=name};objects[#objects+1]=o
            function o:SetVisibility(v)self.visibility=v end
            function o:SetRenderOpacity(v)self.opacity=v end
            function o:SetClipping(v)self.clipping=v end
            function o:SetPosition(v)self.position=v end
            function o:SetSize(v)self.size=v end
            function o:SetBrushFromTexture(t,match)self.texture=t;self.match=match end
            function o:AddChildToCanvas(child)
                self.children[#self.children+1]=child
                local slot=make('slot');child.slot=slot;return slot
            end
            return o
        end
        local lib={ImportFileAsTexture2D=function(_,pc,path)
            imports[#imports+1]=path
            if #imports==failAt then return {valid=false}end
            return {valid=true,index=#imports}
        end}
        local n={valid=function(o)return o and o.valid==true end,
            find=function(path)eq(path,'/Script/Engine.Default__KismetRenderingLibrary');if not missingLib then return lib end end,
            log=function(message)logs[#logs+1]=message end}
        local segments={}
        for i=1,3 do segments[i]={ink={widget=make('CanvasPanel'),slot=make('slot')}}end
        local effect=Ink.new(n,'C:/fixture/Scripts/')
        effect:attach({pc={}}, {},segments,make,77,9.6)
        return effect,segments,imports,objects,logs
    end
    test('墨迹贴图由UMG持有且仅首次精确导入，无逐帧资源加载或控件创建',function()
        local effect,segments,imports,objects=fixture()
        eq(effect.textured,true);eq(#imports,16)
        for index,path in ipairs(imports)do
            eq(path,'C:/fixture/Scripts/../UI/Ink/frame'..string.format('%02d',index-1)..'.png')
        end
        local total=#objects
        for _,segment in ipairs(segments)do
            local layer=segment.ink
            eq(#layer.widget.children,segment==segments[1]and 32 or 16)
            for index,image in ipairs(layer.frames)do
                eq(image.texture.index,index);eq(image.match,false)
                eq(image.slot.position.X,0);eq(image.slot.position.Y,0)
                eq(image.slot.size.X,119);eq(image.slot.size.Y,51.6)
            end
        end
        for step=0,100 do effect:draw(step*.05,.95)end
        eq(#objects,total);eq(#imports,16)
        for _,segment in ipairs(segments)do
            local painted=0
            for _,image in ipairs(segment.ink.frames)do
                if image.visibility==4 then painted=painted+1 end
            end
            eq(painted,2)
        end
    end)
    test('墨迹循环连续、各段错相、暂停静止且透明度关闭后隐藏',function()
        local effect,segments=fixture()
        effect:draw(0,.6)
        local first=segments[1].ink
        eq(first.active,1);eq(first.frames[1].opacity,1)
        eq(segments[2].ink.active~=first.active,true)
        effect:draw(Ink.period-1e-8,.6);eq(first.active,16)
        effect:draw(Ink.period,.6);eq(first.active,1)
        effect:draw(.43,.6)
        local index,opacity=first.active,first.frames[first.active].opacity
        effect:draw(.43,.6);eq(first.active,index);eq(first.frames[index].opacity,opacity)
        effect:draw(.43,0);eq(first.widget.opacity,0)
        effect:draw(.43,.6);eq(first.widget.opacity,.6)
        eq(first.frames[index].opacity,opacity)
    end)
    test('贴图库缺失只回退中空框，不中断HUD',function()
        local effect,segments,imports,objects,logs=fixture(nil,true)
        eq(effect.textured,false);eq(#imports,0);eq(#logs,1)
        eq(logs[1]:find('failed',1,true)~=nil,true)
        effect:draw(.5,.9)
        for _,segment in ipairs(segments)do
            local ink=segment.ink
            eq(ink.widget.opacity,.9);eq(#ink.images,4)
            for _,image in ipairs(ink.images)do eq(image.slot.size.X==1.5 or image.slot.size.Y==1.5,true)end
        end
    end)
    test('部分贴图导入失败时旧帧保持隐藏且不反复读取',function()
        local effect,segments,imports,objects,logs=fixture(7)
        eq(effect.textured,false);eq(#imports,7);eq(#logs,1)
        local total=#objects
        effect:draw(0,1);effect:draw(2,0);effect:draw(3,1)
        eq(#objects,total);eq(#imports,7)
        for _,segment in ipairs(segments)do
            eq(#segment.ink.images,10)
            for index=1,6 do eq(segment.ink.images[index].visibility,2)end
        end
    end)
    test('墨迹进入退出平滑渐变、重复窗口不中断且游戏时间暂停冻结',function()
        local effect,segments,imports,objects=fixture()
        local first=segments[1].ink
        local total=#objects
        effect:update(0,false,.95);eq(first.widget.opacity,0)
        effect:update(1,true,.95);eq(first.widget.opacity,0)
        effect:update(1.11,true,.95)
        local middle=first.widget.opacity
        eq(middle>0 and middle<.95,true)
        effect:update(1.22,true,.95);eq(first.widget.opacity>middle,true)
        local peak=first.widget.opacity
        effect:update(1.22,true,.95);eq(first.widget.opacity,peak)
        effect:update(2.2,true,.95);eq(first.widget.opacity<peak,true)
        effect:update(3.4,true,.95);eq(first.widget.opacity>peak,true)
        local before=first.widget.opacity
        effect:update(3.4,false,.95);eq(first.widget.opacity,before)
        effect:update(3.55,false,.95);eq(first.widget.opacity<before and first.widget.opacity>0,true)
        local interrupted=first.widget.opacity
        effect:update(3.55,true,.95);eq(first.widget.opacity,interrupted)
        effect:update(3.77,true,.95);eq(first.widget.opacity>interrupted,true)
        effect:update(4,false,.95);effect:update(4.31,false,.95);eq(first.widget.opacity,0)
        effect:update(5,true,0);effect:update(5.3,true,0);eq(first.widget.opacity,0)
        effect:update(0,true,.95);eq(first.widget.opacity,0)
        effect:update(.3,true,.95);eq(first.widget.opacity>0,true)
        eq(#objects,total);eq(#imports,16)
    end)
    test('烟墨大小仅修改后分批载入且成功后整体切换，原控件和动画保持',function()
        local effect,segments,imports,objects=fixture()
        local total=#objects
        eq(effect:configure(3,2),false);eq(#imports,16)
        for index=1,15 do
            eq(effect:configure(5.0,4.0),false)
            eq(#imports,16+index)
            eq(effect.currentKey,'3x2')
            eq(segments[1].ink.frames[1].texture.index,1)
            eq(effect.staging[index].texture.index,16+index)
        end
        effect:draw(.4,.9)
        local active=segments[1].ink.active
        eq(effect:configure(5,4),true)
        eq(effect.currentKey,'5x4');eq(effect.pending,nil)
        eq(segments[1].ink.active,active)
        eq(imports[17],'C:/fixture/Scripts/../UI/Ink/Presets/5x4/frame00.png')
        for _,segment in ipairs(segments)do
            eq(segment.ink.margin,35)
            eq(segment.ink.slot.size.X,147);eq(segment.ink.slot.size.Y,79.6)
            for index,image in ipairs(segment.ink.frames)do
                eq(image.texture.index,16+index)
                eq(image.slot.size.X,147);eq(image.slot.size.Y,79.6)
            end
        end
        for i=1,50 do eq(effect:configure(5,4),false)end
        eq(#imports,32);eq(#objects,total)
        eq(effect:configure(2,1),false);eq(#imports,33)
        eq(effect:configure(5,4),false);eq(effect.pending,nil)
        eq(#imports,33);eq(effect.currentKey,'5x4')
    end)
    test('烟墨热换贴图失败保持前值，错误预设不反复重试，改新值可恢复',function()
        local effect,segments,imports,objects,logs=fixture(19)
        local total=#objects
        for i=1,3 do eq(effect:configure(1,1),false)end
        eq(#imports,19);eq(effect.currentKey,'3x2')
        eq(effect.pending,nil);eq(#logs,2)
        for i=1,10 do eq(effect:configure(1,1),false)end
        eq(#imports,19);eq(segments[1].ink.frames[1].texture.index,1)
        for i=1,15 do eq(effect:configure(2,3),false)end
        eq(effect:configure(2,3),true);eq(effect.currentKey,'2x3')
        for _,bad in ipairs({{0,2},{6,2},{2,0},{2,5},{1.5,2},{2,1.5}})do
            eq(effect:configure(bad[1],bad[2]),false)
        end
        eq(#imports,35);eq(#objects,total)
    end)
    return results,count
end
