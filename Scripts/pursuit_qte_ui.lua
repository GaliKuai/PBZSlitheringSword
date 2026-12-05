-- Render the native binding and remaining time without an entrance animation.
local M={}
local GLYPH='/Game/PBZContent/UI/Foundation/Widgets/InputActionWidget.InputActionWidget_C'
function M.new(N)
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
        self.widget=nil;self.timer=nil;self.lastTime=nil;self.window=nil;self.scope=nil;self.projected=nil
    end
    function s:show(c,w,input,preview)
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
        local slot=canvas:AddChildToCanvas(icon)
        slot:SetPosition({X=32,Y=32})
        slot:SetAlignment({X=.5,Y=.5})
        slot:SetSize({X=40,Y=40})
        if not preview then
            local timer=make(asset('/Script/UMG.TextBlock'),tree,'Timer')
            timer.Font.Size=14
            timer:SetJustification(1)
            timer:SetShadowColorAndOpacity({R=0,G=0,B=0,A=1})
            timer:SetShadowOffset({X=1,Y=1})
            timer:SetVisibility(2)
            local timerSlot=canvas:AddChildToCanvas(timer)
            timerSlot:SetPosition({X=0,Y=54})
            timerSlot:SetSize({X=64,Y=22})
            self.timer=timer
        end
        attach(widget,64,10)
        icon:SetPBZInputAction(input)
        icon:SetVisibility(4)
        icon:SetRenderOpacity(1)
        self.scope=c.scope;self.window=w
        N.log('QTE independent glyph created; preview='..tostring(preview==true)..'; early='..tostring(w.untilTime==nil))
    end
    function s:update(c,w,input,paused,preview)
        local actor=N.resolve(w.target)
        if not actor then self:remove();return false end
        if self.window~=w or self.scope~=c.scope or not N.valid(self.widget)then self:show(c,w,input,preview)end
        if self.timer and w.untilTime then
            local remaining=string.format('%.1f',math.ceil(math.max(0,w.untilTime-c.now)*10)/10)
            if self.lastTime~=remaining then
                self.timer:SetText(FText(remaining))
                self.timer:SetVisibility(4)
                self.lastTime=remaining
            end
        end
        local position=actor:K2_GetActorLocation();position.Z=position.Z+100
        local screen={X=0,Y=0}
        local projected
        if preview then
            local size=assert(N.find('/Script/UMG.Default__WidgetLayoutLibrary')):GetViewportSize(c.pc)
            screen.X=size.X*.5;screen.Y=size.Y*.45;projected=true
        else projected=c.pc:ProjectWorldLocationToScreen(position,screen,true)end
        local visibility=projected and not paused and 4 or 2
        self.widget:SetVisibility(visibility)
        if projected then
            self.widget:SetPositionInViewport(screen,true)
            if not self.projected then N.log('QTE positioned x='..screen.X..' y='..screen.Y..' preview='..tostring(preview==true));self.projected=true end
        end
        return projected and not paused
    end
    return s
end
return M
