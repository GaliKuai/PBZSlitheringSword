-- Owned viewport widget. No global widget/object enumeration.
local M={}
function M.new(N,cfg)
    local h={serial=0,segments={}}
    local colors={purple={R=.66,G=.18,B=1,A=1},red={R=1,G=.13,B=.22,A=1},blue={R=.12,G=.5,B=1,A=1},gold={R=1,G=.72,B=.12,A=1}}
    local function make(kind,outer,name)
        local o=StaticConstructObject(assert(N.find('/Script/UMG.'..kind)),outer,FName(name),EObjectFlags.RF_Transient)
        assert(N.valid(o),'widget construction failed '..kind);return o
    end
    function h:remove()
        if N.valid(self.widget)then self.widget:RemoveFromParent()end
        self.widget=nil;self.scope=nil;self.segments={}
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
            for _,name in ipairs({'base','glow','fill','gold'})do
                local image=make('Image',tree,name..i)
                local slot=canvas:AddChildToCanvas(image)
                slot:SetPosition({X=cfg.hudOffsetX+(i-1)*(width+6),Y=cfg.hudOffsetY})
                slot:SetSize({X=width,Y=cfg.hudHeight})
                image:SetRenderShear({X=-.35,Y=0})
                layers[name]={widget=image,slot=slot}
            end
            layers.base.widget:SetColorAndOpacity({R=.09,G=.06,B=.13,A=.8})
            self.segments[i]=layers
        end
        w:SetVisibility(4) -- HitTestInvisible, no interception of combat input.
        assert(w:AddToPlayerScreen(5),'viewport attach failed')
    end
    function h:update(c,s)
        if not c or not c.alive or(not c.softSword and s.mode=='purple')then
            if N.valid(self.widget)then self.widget:SetVisibility(1)end;return
        end
        if self.scope~=c.scope or not N.valid(self.widget)then self:create(c)end
        self.widget:SetVisibility(4)
        local mode=s.mode:match('^(%a+)');local color=colors[mode]or colors.purple
        local width=(cfg.hudWidth-12)/3
        for i,layers in ipairs(self.segments)do
            local fill=math.max(0,math.min(1,s.energy/100-i+1))
            local gold=math.max(0,math.min(1,s.charge*3-i+1))
            layers.fill.slot:SetSize({X=width*fill,Y=cfg.hudHeight});layers.fill.widget:SetColorAndOpacity(color)
            layers.gold.slot:SetSize({X=width*gold,Y=cfg.hudHeight});layers.gold.widget:SetColorAndOpacity(colors.gold)
            local glow=(s.window and s.window.tier==3)or s.mode=='gold'or s.charge>=1
            layers.glow.slot:SetSize({X=width*fill,Y=cfg.hudHeight+4})
            layers.glow.widget:SetColorAndOpacity({R=color.R,G=color.G,B=color.B,A=glow and .35 or 0})
        end
    end
    return h
end
return M
