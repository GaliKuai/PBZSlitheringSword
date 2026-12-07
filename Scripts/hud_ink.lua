-- Exact file imports only. Each cached texture is owned by Image.Brush so that
-- inactive frames stay referenced by UMG, not just by a Lua UObject wrapper.
local M={margin=14,frames=16,period=2.4}
function M.new(N,dir)
    local effect={layers={}}
    function effect:attach(c,tree,segments,make,width,height)
        for i,layers in ipairs(segments)do
            self.layers[i]=layers.ink
            layers.ink.images={}
            layers.ink.frames={}
            layers.ink.widget:SetClipping(0) -- Inherit: the ink margin is in-bounds.
        end
        local ok,why=pcall(function()
            local lib=assert(N.find('/Script/Engine.Default__KismetRenderingLibrary'),'rendering library unavailable')
            for frame=1,M.frames do
                local path=dir..'../UI/Ink/frame'..string.format('%02d',frame-1)..'.png'
                local texture=lib:ImportFileAsTexture2D(c.pc,path)
                assert(N.valid(texture),'texture import failed: '..path)
                for i,layer in ipairs(self.layers)do
                    local image=make('Image',tree,'Ink'..i..'Frame'..frame)
                    image:SetVisibility(2)
                    image:SetBrushFromTexture(texture,false)
                    local slot=layer.widget:AddChildToCanvas(image)
                    slot:SetPosition({X=0,Y=0})
                    slot:SetSize({X=width+2*M.margin,Y=height+2*M.margin})
                    layer.images[#layer.images+1]=image
                    layer.frames[frame]=image
                end
            end
        end)
        self.textured=ok
        if ok then
            N.log('INK texture animation '..M.frames..' frames loaded')
        else
            -- An unsupported import must not remove the energy HUD or silently
            -- pretend the animation works. Show a hollow frame and one error.
            N.log('INK texture animation failed: '..tostring(why)..'; using static hollow frame')
            for i,layer in ipairs(self.layers)do
                layer.frames=nil
                local edges={
                    {x=M.margin-1,y=M.margin-1,w=width+2,h=1.5},
                    {x=M.margin-1,y=M.margin+height-.5,w=width+2,h=1.5},
                    {x=M.margin-1,y=M.margin,w=1.5,h=height},
                    {x=M.margin+width-.5,y=M.margin,w=1.5,h=height},
                }
                for j,edge in ipairs(edges)do
                    local image=make('Image',tree,'Ink'..i..'Fallback'..j)
                    local slot=layer.widget:AddChildToCanvas(image)
                    slot:SetPosition({X=edge.x,Y=edge.y});slot:SetSize({X=edge.w,Y=edge.h})
                    layer.images[#layer.images+1]=image
                end
            end
        end
    end
    function effect:draw(elapsed,opacity)
        for i,layer in ipairs(self.layers)do
            if layer.opacity~=opacity then layer.widget:SetRenderOpacity(opacity);layer.opacity=opacity end
            if self.textured and opacity>0 then
                local position=math.max(0,elapsed)/M.period*M.frames+(i-1)*M.frames/3
                local index=math.floor(position)%M.frames+1
                local nextIndex=index%M.frames+1
                if layer.active~=index then
                    if layer.active then
                        layer.frames[layer.active]:SetVisibility(2)
                        layer.frames[layer.active%M.frames+1]:SetVisibility(2)
                    end
                    layer.frames[index]:SetVisibility(4)
                    layer.frames[nextIndex]:SetVisibility(4)
                    layer.active=index
                end
                local fraction=position%1
                layer.frameOpacity=layer.frameOpacity or{}
                if layer.frameOpacity[index]~=1-fraction then
                    layer.frames[index]:SetRenderOpacity(1-fraction);layer.frameOpacity[index]=1-fraction
                end
                if layer.frameOpacity[nextIndex]~=fraction then
                    layer.frames[nextIndex]:SetRenderOpacity(fraction);layer.frameOpacity[nextIndex]=fraction
                end
            end
        end
    end
    function effect:update(now,ready,opacity,render)
        ready=ready==true
        if self.lastTime and now<self.lastTime then
            self.ready=nil;self.level=0;self.transitionAt=nil;self.animationAt=nil
        end
        self.lastTime=now
        if self.ready~=ready then
            self.ready=ready;self.from=self.level or 0;self.transitionAt=now
            if ready and (self.level or 0)==0 then self.animationAt=now end
        end
        local duration=ready and .22 or .30
        local progress=math.min(1,math.max(0,now-self.transitionAt)/duration)
        local eased=progress*progress*(3-2*progress)
        self.level=self.from+((ready and 1 or 0)-self.from)*eased
        local elapsed=math.max(0,now-(self.animationAt or now))
        -- Soft opacity breathing follows game time, including pause and exit.
        local breath=.55+.45*(.5+.5*math.cos(elapsed*math.pi*2/M.period))
        if render~=false then self:draw(elapsed,opacity*self.level*breath)end
    end
    return effect
end
return M
