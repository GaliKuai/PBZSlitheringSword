-- Render the native binding and remaining time without an entrance animation.
local M={}
local GLYPH='/Game/PBZContent/UI/Foundation/Widgets/InputActionWidget.InputActionWidget_C'
function M.new(N,palette)
    local s={serial=0}
    local function asset(path)
        local object=N.find(path)
        if not object and type(LoadAsset)=='function'then object=LoadAsset(path)end
        assert(N.valid(object),'QTE widget class unavailable: '..path)
        return object
    end
    local function attach(widget,size,z)
        widget:SetVisibility(4)
        widget:SetDesiredSizeInViewport({X=size,Y=size})
        widget:SetAlignmentInViewport({X=.5,Y=.5})
        assert(widget:AddToPlayerScreen(z),'QTE viewport attach failed')
    end
    function s:remove()
        if N.valid(self.widget)then self.widget:RemoveFromParent()end
        self.widget=nil;self.timer=nil;self.shadow=nil;self.tint=nil;self.lastColors=nil;self.lastTime=nil;self.window=nil;self.scope=nil;self.projected=nil
    end
    function s:show(c,w,input)
        self:remove()
        self.serial=self.serial+1
        local lib=assert(N.find('/Script/UMG.Default__WidgetBlueprintLibrary'))
        local widget=lib:Create(c.pc,asset('/Script/UMG.UserWidget'),c.pc)
        assert(N.valid(widget),'QTE glyph container creation failed')
        self.widget=widget
        local function make(class,outer,suffix)
            local object=StaticConstructObject(class,outer,FName('PBZPursuit'..self.serial..suffix),EObjectFlags.RF_Transient)
            assert(N.valid(object),'QTE widget construction failed: '..suffix)
            return object
        end
        local tree=make(asset('/Script/UMG.WidgetTree'),widget,'Tree')
        widget.WidgetTree=tree
        local canvas=make(asset('/Script/UMG.CanvasPanel'),tree,'Canvas')
        tree.RootWidget=canvas
        local icon=make(asset(GLYPH),tree,'Glyph')
        local tint=make(asset('/Script/UMG.Border'),tree,'GlyphTint')
        tint:SetBrushColor({R=0,G=0,B=0,A=0})
        tint:SetPadding({Left=0,Top=0,Right=0,Bottom=0})
        tint:SetContent(icon);self.tint=tint
        local slot=canvas:AddChildToCanvas(tint)
        slot:SetPosition({X=32,Y=32})
        slot:SetAlignment({X=.5,Y=.5})
        slot:SetSize({X=56,Y=56})
        for _,name in ipairs({'shadow','timer'})do
            local timer=make(asset('/Script/UMG.TextBlock'),tree,name)
            timer.Font.Size=14
            timer:SetJustification(1)
            timer:SetShadowOffset({X=0,Y=0})
            timer:SetVisibility(2)
            local timerSlot=canvas:AddChildToCanvas(timer)
            local offset=name=='shadow'and 1 or 0
            timerSlot:SetPosition({X=offset,Y=64+offset})
            timerSlot:SetSize({X=64,Y=22})
            self[name]=timer
        end
        attach(widget,64,10)
        icon:SetPBZInputAction(input)
        icon:SetVisibility(4)
        icon:SetRenderOpacity(1)
        self.scope=c.scope;self.window=w
    end
    function s:applyColors()
        local colors=palette.values
        if self.lastColors==colors then return end
        self.timer:SetColorAndOpacity({SpecifiedColor=palette.rgb(colors.qteTimer),ColorUseRule=0})
        self.timer:SetRenderOpacity(colors.qteTimer.A)
        self.shadow:SetColorAndOpacity({SpecifiedColor=palette.rgb(colors.qteShadow),ColorUseRule=0})
        self.shadow:SetRenderOpacity(colors.qteShadow.A)
        self.tint:SetContentColorAndOpacity(palette.rgb(colors.qteGlyph))
        self.tint:SetRenderOpacity(colors.qteGlyph.A)
        self.lastColors=colors
    end
    function s:update(c,w,input,paused)
        local actor=N.resolve(w.target)
        if not actor then self:remove();return false end
        palette:update(os.time())
        if self.window~=w or self.scope~=c.scope or not N.valid(self.widget)then self:show(c,w,input)end
        self:applyColors()
        if self.timer and w.untilTime then
            local remaining=string.format('%.1f',math.ceil(math.max(0,w.untilTime-c.now)*10)/10)
            if self.lastTime~=remaining then
                self.timer:SetText(FText(remaining))
                self.timer:SetVisibility(4)
                self.shadow:SetText(FText(remaining))
                self.shadow:SetVisibility(4)
                self.lastTime=remaining
            end
        end
        local position=actor:K2_GetActorLocation();position.Z=position.Z+100
        local screen={X=0,Y=0}
        local projected
        projected=c.pc:ProjectWorldLocationToScreen(position,screen,true)
        local visibility=projected and not paused and 4 or 2
        self.widget:SetVisibility(visibility)
        if projected then
            self.widget:SetPositionInViewport(screen,true)
            if not self.projected then N.log('QTE positioned x='..screen.X..' y='..screen.Y);self.projected=true end
        end
        return projected and not paused
    end
    return s
end
return M
