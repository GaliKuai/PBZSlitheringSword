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
    function h:remove()
        if N.valid(self.widget)then self.widget:RemoveFromParent()end
        self.widget=nil;self.scope=nil;self.segments={};self.label=nil;self.labelSlot=nil;self.lastColors=nil;self.lastLabel=nil;self.lastRedOffer=nil
    end
    function h:applyLayout()
        local width=(cfg.hudWidth-12)/3
        for i,layers in ipairs(self.segments)do
            for name,layer in pairs(layers)do
                local border=name=='outline'and 1 or 0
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
            for _,name in ipairs({'outline','base','glow','fill','gold'})do
                local image=make('Image',tree,name..i)
                local slot=canvas:AddChildToCanvas(image)
                slot:SetAnchors({Minimum={X=0,Y=1},Maximum={X=0,Y=1}})
                local border=name=='outline'and 1 or 0
                slot:SetSize({X=width+2*border,Y=cfg.hudHeight+2*border})
                layers[name]={widget=image,slot=slot}
            end
            self.segments[i]=layers
        end
        local label=make('TextBlock',tree,'EnergyLabel'..self.serial);self.label=label
        label.Font.Size=12;label:SetShadowOffset({X=1,Y=1})
        local labelSlot=canvas:AddChildToCanvas(label);self.labelSlot=labelSlot
        labelSlot:SetAnchors({Minimum={X=0,Y=1},Maximum={X=0,Y=1}})
        labelSlot:SetSize({X=100,Y=32})
        self:applyLayout()
        w:SetVisibility(2) -- Fail closed until native HUD visibility is known.
        assert(w:AddToPlayerScreen(5),'viewport attach failed')
        N.log('HUD created: three bottom-anchored segments x='..OFFSET_X..' reference_y='..OFFSET_Y..' width='..cfg.hudWidth)
    end
    function h:applyColors()
        local colors=palette.values
        if self.lastColors==colors then return end
        self.label:SetColorAndOpacity({SpecifiedColor=colors.label,ColorUseRule=0})
        self.label:SetShadowColorAndOpacity(colors.shadow)
        for _,layers in ipairs(self.segments)do
            layers.outline.widget:SetColorAndOpacity(colors.outline)
            layers.base.widget:SetColorAndOpacity(colors.base)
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
        if redOffer then
            text=blueOffer and 'B · 剑花如盾\n切刀 · 转蓝' or 'B · 剑花如盾'
        elseif blueOffer then
            text='切刀 · 转蓝'
        elseif s.charge>=1 and s:goldHeld() then
            text='松开防御 · 转金'
        end
        if self.lastLabel~=text then self.label:SetText(FText(text));self.lastLabel=text end
        local colors=palette.values
        local mode=s.mode:match('^(%a+)')
        local color=colors[mode]or colors.purple
        local goldGlow=s.mode=='gold' or s.charge>=1
        local glowColor=choice and colors.choiceGlow or {R=color.R,G=color.G,B=color.B,A=goldGlow and colors.GlowOpacity/100 or 0}
        local width=(cfg.hudWidth-12)/3
        for i,layers in ipairs(self.segments)do
            local fill=math.max(0,math.min(1,s.energy/100-i+1))
            local gold=math.max(0,math.min(1,s.charge*3-i+1))
            layers.fill.slot:SetSize({X=width*fill,Y=cfg.hudHeight});layers.fill.widget:SetColorAndOpacity(choice and colors.choiceFill or color)
            layers.gold.slot:SetSize({X=width*gold,Y=cfg.hudHeight});layers.gold.widget:SetColorAndOpacity(colors.gold)
            layers.glow.slot:SetSize({X=width*fill,Y=cfg.hudHeight+4})
            layers.glow.widget:SetColorAndOpacity(glowColor)
        end
        if redOffer and alpha>0 and self.lastRedOffer~=redOffer then
            N.log('HUD red choice highlighted')
        end
        self.lastRedOffer=alpha>0 and redOffer or nil
    end
    return h
end
return M
