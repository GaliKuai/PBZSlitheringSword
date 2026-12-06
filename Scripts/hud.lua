-- Owned viewport widget. No global widget/object enumeration.
local M={}
function M.new(N,cfg,Visibility,Equipment,Layout)
    local dir=assert(debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])'))
    if not Visibility then
        Visibility=dofile(dir..'hud_visibility.lua')
    end
    if not Equipment then
        Equipment=dofile(dir..'hud_equipment.lua')
    end
    Layout=Layout or dofile(dir..'hud_layout.lua')
    local layout=Layout.new(cfg,dir..'../../../../../../ProjectPBZ/Content/Paks/~mods/PBZSlitheringHUD.txt',N.log)
    local h={serial=0,segments={}}
    local colors={purple={R=.66,G=.18,B=1,A=1},red={R=1,G=.13,B=.22,A=1},blue={R=.12,G=.5,B=1,A=1},gold={R=1,G=.72,B=.12,A=1}}
    local choiceFill={R=.92,G=.62,B=1,A=1}
    local choiceGlow={R=1,G=.86,B=1,A=.95}
    local function make(kind,outer,name)
        local o=StaticConstructObject(assert(N.find('/Script/UMG.'..kind)),outer,FName(name),EObjectFlags.RF_Transient)
        assert(N.valid(o),'widget construction failed '..kind);return o
    end
    function h:remove()
        if N.valid(self.widget)then self.widget:RemoveFromParent()end
        self.widget=nil;self.scope=nil;self.segments={};self.label=nil;self.labelSlot=nil;self.lastLayout=nil;self.lastLabel=nil;self.lastRedOffer=nil
    end
    function h:applyLayout()
        local value=layout.values
        if self.lastLayout==value then return end
        local width=(cfg.hudWidth-12)/3
        for i,layers in ipairs(self.segments)do
            for name,layer in pairs(layers)do
                local border=name=='outline'and 1 or 0
                layer.slot:SetPosition({X=value.OffsetX+(i-1)*(width+6)-border,Y=value.OffsetY-1080-border})
                layer.widget:SetRenderShear({X=value.Slant,Y=0})
            end
        end
        self.labelSlot:SetPosition({X=value.OffsetX+cfg.hudWidth+8,Y=value.OffsetY-1080-3})
        self.lastLayout=value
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
            layers.outline.widget:SetColorAndOpacity({R=.45,G=.2,B=.63,A=.95})
            layers.base.widget:SetColorAndOpacity({R=.07,G=.04,B=.12,A=.95})
            self.segments[i]=layers
        end
        local label=make('TextBlock',tree,'EnergyLabel'..self.serial);self.label=label
        label.Font.Size=12;label:SetColorAndOpacity({SpecifiedColor={R=.78,G=.62,B=.92,A=1},ColorUseRule=0})
        label:SetShadowColorAndOpacity({R=0,G=0,B=0,A=1});label:SetShadowOffset({X=1,Y=1})
        local labelSlot=canvas:AddChildToCanvas(label);self.labelSlot=labelSlot
        labelSlot:SetAnchors({Minimum={X=0,Y=1},Maximum={X=0,Y=1}})
        labelSlot:SetSize({X=100,Y=32})
        self:applyLayout()
        w:SetVisibility(2) -- Fail closed until native HUD visibility is known.
        assert(w:AddToPlayerScreen(5),'viewport attach failed')
        N.log('HUD created: three bottom-anchored segments x='..cfg.hudOffsetX..' reference_y='..cfg.hudOffsetY..' width='..cfg.hudWidth)
    end
    function h:update(c,s,blueBinding)
        if not c or not c.alive then
            self:remove();return
        end
        layout:update(os.time())
        if self.scope~=c.scope or not N.valid(self.widget)then self:create(c)end
        self:applyLayout()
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
        local mode=s.mode:match('^(%a+)')
        local color=colors[mode]or colors.purple
        local goldGlow=s.mode=='gold' or s.charge>=1
        local glowColor=choice and choiceGlow or {R=color.R,G=color.G,B=color.B,A=goldGlow and .35 or 0}
        local width=(cfg.hudWidth-12)/3
        for i,layers in ipairs(self.segments)do
            local fill=math.max(0,math.min(1,s.energy/100-i+1))
            local gold=math.max(0,math.min(1,s.charge*3-i+1))
            layers.fill.slot:SetSize({X=width*fill,Y=cfg.hudHeight});layers.fill.widget:SetColorAndOpacity(choice and choiceFill or color)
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
