-- Owned viewport widget. No global widget/object enumeration.
local M={}
local OFFSET_X,OFFSET_Y,SLANT=152,970,-45
function M.new(N,cfg,Visibility,Equipment,palette)
    local dir=assert(debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])'))
    if not Visibility then
        Visibility=dofile(dir..'hud_visibility.lua')
    end
    if not Equipment then
        Equipment=dofile(dir..'hud_equipment.lua')
    end
    local h={serial=0,segments={}}
    local function make(kind,outer,name)
        local o=StaticConstructObject(assert(N.find('/Script/UMG.'..kind)),outer,FName(name),EObjectFlags.RF_Transient)
        assert(N.valid(o),'widget construction failed '..kind);return o
    end
    local function paint(layer,color)
        layer.widget:SetRenderOpacity(color.A)
        local tint=palette.rgb(color)
        for _,widget in ipairs(layer.images)do widget:SetColorAndOpacity(tint)end
    end
    local function mix(a,b,amount)
        return {R=a.R+(b.R-a.R)*amount,G=a.G+(b.G-a.G)*amount,B=a.B+(b.B-a.B)*amount,A=a.A}
    end
    function h:remove()
        if N.valid(self.widget)then self.widget:RemoveFromParent()end
        self.widget=nil;self.scope=nil;self.segments={};self.label=nil;self.labelSlot=nil;self.shadow=nil;self.lastColors=nil;self.lastLabel=nil;self.lastRedOffer=nil;self.readyAt=nil
    end
    function h:applyLayout()
        local width=(cfg.hudWidth-12)/3
        for i,layers in ipairs(self.segments)do
            for name,layer in pairs(layers)do
                local border=(name=='outline'or name=='ink')and 1 or 0
                layer.slot:SetPosition({X=OFFSET_X+(i-1)*(width+6)-border,Y=OFFSET_Y-1080-border})
                layer.widget:SetRenderShear({X=SLANT,Y=0})
            end
        end
        self.labelSlot:SetPosition({X=OFFSET_X+cfg.hudWidth+8,Y=OFFSET_Y-1080-3})
    end
    function h:create(c)
        self:remove();self.serial=self.serial+1
        local lib=assert(N.find('/Script/UMG.Default__WidgetBlueprintLibrary'))
        local w=lib:Create(c.pc,assert(N.find('/Script/UMG.UserWidget')),c.pc)
        assert(N.valid(w));self.widget=w;self.scope=c.scope
        local tree=make('WidgetTree',w,'PBZSlitheringTree'..self.serial);w.WidgetTree=tree
        local canvas=make('CanvasPanel',tree,'Root');tree.RootWidget=canvas
        local width=(cfg.hudWidth-12)/3
        for i=1,3 do
            local layers={}
            for _,name in ipairs({'outline','base','glow','fill','gold','ink'})do
                local container=name=='outline'or name=='ink'
                local image=make(container and'CanvasPanel'or'Image',tree,name..i)
                local slot=canvas:AddChildToCanvas(image)
                slot:SetAnchors({Minimum={X=0,Y=1},Maximum={X=0,Y=1}})
                local border=container and 1 or 0
                slot:SetSize({X=width+2*border,Y=cfg.hudHeight+2*border})
                local images={image}
                if name=='outline'then
                    images={}
                    local edges={
                        {x=0,y=0,w=width+2,h=1},
                        {x=0,y=cfg.hudHeight+1,w=width+2,h=1},
                        {x=0,y=1,w=1,h=cfg.hudHeight},
                        {x=width+1,y=1,w=1,h=cfg.hudHeight},
                    }
                    for index,edge in ipairs(edges)do
                        local stroke=make('Image',tree,'Outline'..i..'Edge'..index)
                        local strokeSlot=image:AddChildToCanvas(stroke)
                        strokeSlot:SetPosition({X=edge.x,Y=edge.y})
                        strokeSlot:SetSize({X=edge.w,Y=edge.h})
                        images[index]=stroke
                    end
                elseif name=='ink'then
                    -- Layer short, uneven strokes with faint wider edges to
                    -- suggest dry brush and ink bleed around the hollow frame.
                    images={}
                    local strokes={
                        {x=.02,w=.24,y=-1.4,h=2.4,a=.12},
                        {x=.34,w=.29,y=-1,h=1.8,a=.1},
                        {x=.71,w=.25,y=-1.3,h=2.2,a=.12},
                        {x=.08,w=.3,y=cfg.hudHeight+.4,h=2.1,a=.1},
                        {x=.53,w=.37,y=cfg.hudHeight+.7,h=1.9,a=.12},
                        {x=.01,w=.17,y=-.3,h=.8,a=.85},
                        {x=.22,w=.3,y=-.1,h=.6,a=.65},
                        {x=.56,w=.16,y=-.4,h=1,a=.9},
                        {x=.78,w=.2,y=0,h=.6,a=.7},
                        {x=.04,w=.22,y=cfg.hudHeight+1,h=.6,a=.6},
                        {x=.32,w=.26,y=cfg.hudHeight+.9,h=.8,a=.9},
                        {x=.64,w=.32,y=cfg.hudHeight+1.2,h=.5,a=.65},
                    }
                    for index,stroke in ipairs(strokes)do
                        local brush=make('Image',tree,'Ink'..i..'Stroke'..index)
                        local brushSlot=image:AddChildToCanvas(brush)
                        brushSlot:SetPosition({X=stroke.x*(width+2),Y=stroke.y})
                        brushSlot:SetSize({X=stroke.w*(width+2),Y=stroke.h})
                        brush:SetRenderOpacity(stroke.a)
                        images[index]=brush
                    end
                    image:SetRenderOpacity(0)
                end
                layers[name]={widget=image,slot=slot,images=images}
            end
            self.segments[i]=layers
        end
        for _,name in ipairs({'shadow','label'})do
            local label=make('TextBlock',tree,'Energy'..name..self.serial);self[name]=label
            label.Font.Size=12
            label:SetShadowOffset({X=0,Y=0})
            local slot=canvas:AddChildToCanvas(label)
            slot:SetAnchors({Minimum={X=0,Y=1},Maximum={X=0,Y=1}})
            slot:SetSize({X=100,Y=32})
            local offset=name=='shadow'and 1 or 0
            slot:SetPosition({X=OFFSET_X+cfg.hudWidth+8+offset,Y=OFFSET_Y-1080-3+offset})
            if name=='label'then self.labelSlot=slot end
        end
        self:applyLayout()
        w:SetVisibility(2) -- Fail closed until native HUD visibility is known.
        assert(w:AddToPlayerScreen(5),'viewport attach failed')
        N.log('HUD created: three bottom-anchored segments x='..OFFSET_X..' reference_y='..OFFSET_Y..' width='..cfg.hudWidth)
    end
    function h:applyColors()
        local colors=palette.values
        if self.lastColors==colors then return end
        self.label:SetColorAndOpacity({SpecifiedColor=palette.rgb(colors.label),ColorUseRule=0})
        self.label:SetRenderOpacity(colors.label.A)
        self.shadow:SetColorAndOpacity({SpecifiedColor=palette.rgb(colors.shadow),ColorUseRule=0})
        self.shadow:SetRenderOpacity(colors.shadow.A)
        for _,layers in ipairs(self.segments)do
            paint(layers.outline,colors.outline)
            paint(layers.base,colors.base)
            local inkColor=palette.rgb(mix(colors.purple,colors.choiceGlow,.4))
            for _,stroke in ipairs(layers.ink.images)do stroke:SetColorAndOpacity(inkColor)end
        end
        self.lastColors=colors
    end
    function h:update(c,s,blueBinding)
        if not c or not c.alive then
            self:remove();return
        end
        palette:update(os.time())
        if self.scope~=c.scope or not N.valid(self.widget)then self:create(c)end
        self:applyColors()
        local ok,alpha,reason=pcall(Visibility.read,N,c,Equipment,s,blueBinding)
        if not ok then reason='native visibility read failed: '..tostring(alpha);alpha=0 end
        local status=alpha>0 and'visible'or'hidden: '..tostring(reason)
        if self.visibilityStatus~=status then
            self.visibilityStatus=status;N.log('HUD visibility '..status)
        end
        self.widget:SetRenderOpacity(alpha)
        self.widget:SetVisibility(alpha>0 and 4 or 2) -- no combat input interception
        local text='势能'
        local redOffer=s:redOffer(c.now)
        local blueOffer=s:blueOffer()
        local choice=redOffer or blueOffer
        local ready=choice and s.mode=='purple'
        if ready then self.readyAt=self.readyAt or c.now else self.readyAt=nil end
        if redOffer then
            text=blueOffer and 'B · 剑花如盾\n切刀 · 转蓝' or 'B · 剑花如盾'
        elseif blueOffer then
            text='切刀 · 转蓝'
        elseif s.charge>=1 and s:goldHeld() then
            text='松开防御 · 转金'
        end
        if self.lastLabel~=text then
            self.label:SetText(FText(text));self.shadow:SetText(FText(text));self.lastLabel=text
        end
        local colors=palette.values
        local mode=s.mode:match('^(%a+)')
        local color=colors[mode]or colors.purple
        local goldGlow=s.mode=='gold' or s.charge>=1
        local glowColor={R=color.R,G=color.G,B=color.B,A=goldGlow and colors.GlowOpacity/100 or 0}
        local fillColor=ready and mix(color,colors.choiceFill,.08*colors.choiceFill.A) or color
        local inkOpacity=0
        if ready then
            local elapsed=math.max(0,c.now-self.readyAt)
            inkOpacity=colors.choiceGlow.A*(.55+.2*math.cos(elapsed*math.pi*2/1.4))
        end
        local width=(cfg.hudWidth-12)/3
        for i,layers in ipairs(self.segments)do
            local fill=math.max(0,math.min(1,s.energy/100-i+1))
            local gold=math.max(0,math.min(1,s.charge*3-i+1))
            layers.fill.slot:SetSize({X=width*fill,Y=cfg.hudHeight});paint(layers.fill,fillColor)
            layers.gold.slot:SetSize({X=width*gold,Y=cfg.hudHeight});paint(layers.gold,colors.gold)
            layers.glow.slot:SetSize({X=width*fill,Y=cfg.hudHeight+4})
            paint(layers.glow,glowColor)
            layers.ink.widget:SetRenderOpacity(inkOpacity)
        end
        if redOffer and alpha>0 and self.lastRedOffer~=redOffer then
            N.log('HUD red choice highlighted')
        end
        self.lastRedOffer=alpha>0 and redOffer or nil
    end
    return h
end
return M
