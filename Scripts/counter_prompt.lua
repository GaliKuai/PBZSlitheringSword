-- Owned, noninteractive viewport text. No lookup of native widgets.
local M={}
function M.new(N)
    local s={serial=0}
    function s:remove()
        if N.valid(self.widget)then self.widget:RemoveFromParent()end
        self.widget=nil;self.text=nil;self.scope=nil;self.last=nil
    end
    function s:update(c,text,glow)
        if not c or text==''then self:remove();return end
        if self.scope~=c.scope or not N.valid(self.widget)then
            self:remove();self.serial=self.serial+1
            local function make(kind,outer,suffix)
                return assert(StaticConstructObject(assert(N.find('/Script/UMG.'..kind)),outer,FName('PBZSlitheringPrompt'..self.serial..suffix),EObjectFlags.RF_Transient))
            end
            local widget=assert(N.find('/Script/UMG.Default__WidgetBlueprintLibrary')):Create(c.pc,assert(N.find('/Script/UMG.UserWidget')),c.pc)
            assert(N.valid(widget),'counter prompt creation failed');self.widget=widget
            local tree=make('WidgetTree',widget,'Tree');widget.WidgetTree=tree
            local canvas=make('CanvasPanel',tree,'Canvas');tree.RootWidget=canvas
            local label=make('TextBlock',tree,'Label');self.text=label
            label.Font.Size=14;label:SetJustification(1)
            label:SetShadowColorAndOpacity({R=0,G=0,B=0,A=1});label:SetShadowOffset({X=1,Y=1})
            local slot=canvas:AddChildToCanvas(label)
            slot:SetAnchors({Minimum={X=.5,Y=.84},Maximum={X=.5,Y=.84}})
            slot:SetPosition({X=-300,Y=0});slot:SetSize({X=600,Y=95})
            widget:SetVisibility(4);assert(widget:AddToPlayerScreen(8),'counter prompt viewport attach failed')
            self.scope=c.scope;N.log('WINDOW prompt ready; own viewport widget')
        end
        self.text:SetColorAndOpacity({SpecifiedColor=glow and{R=.95,G=.6,B=1,A=1}or{R=.72,G=.32,B=1,A=1},ColorUseRule=0})
        if self.last~=text then self.text:SetText(FText(text));self.last=text end
    end
    return s
end
return M
