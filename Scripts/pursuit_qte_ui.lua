-- Own an instance of the game's actual weapon-pursuit prompt. Never hook its
-- Blueprint/PuerTS forwarding functions or edit a native widget instance.
local M={}
local CLASS='/PBZCombatAsset/Config/WG_ExecutePoint_ShachiWeapon.WG_ExecutePoint_ShachiWeapon_C'
function M.new(N)
    local s={}
    function s:remove()
        if N.valid(self.widget)then self.widget:RemoveFromParent()end
        self.widget=nil;self.window=nil;self.scope=nil
    end
    function s:show(c,w,input)
        self:remove()
        local cls=N.find(CLASS)
        if not cls and type(LoadAsset)=='function'then cls=LoadAsset(CLASS)end
        assert(N.valid(cls),'native pursuit widget class unavailable')
        local lib=assert(N.find('/Script/UMG.Default__WidgetBlueprintLibrary'))
        local widget=lib:Create(c.pc,cls,c.pc)
        assert(N.valid(widget),'native pursuit widget creation failed');self.widget=widget
        widget:SetVisibility(4);widget:SetDesiredSizeInViewport({X=160,Y=160})
        widget:SetAlignmentInViewport({X=.5,Y=.5})
        assert(widget:AddToPlayerScreen(9),'native pursuit widget viewport attach failed')
        local icon=widget.InputActionWidget
        assert(N.valid(icon),'native pursuit action glyph unavailable')
        icon:SetPBZInputAction(input)
        local animation=widget.AI_ExecutePointTriggerCountdownStart
        assert(N.valid(animation),'native pursuit countdown animation unavailable')
        local remaining=math.max(.001,w.untilTime-c.now)
        local length=animation:GetEndTime()
        assert(length>0,'native pursuit countdown has no duration')
        widget:PlayAnimation(animation,0,1,0,length/remaining,false)
        self.scope=c.scope;self.window=w
        N.log('QTE native widget shown; original action glyph; remaining='..remaining)
    end
    function s:update(c,w,input,paused)
        if self.window~=w or self.scope~=c.scope or not N.valid(self.widget)then self:show(c,w,input)end
        local actor=N.resolve(w.target)
        if not actor then self:remove();return false end
        local position=actor:GetActorLocation();position.Z=position.Z+100
        local screen={X=0,Y=0}
        local projected=c.pc:ProjectWorldLocationToScreen(position,screen,true)
        self.widget:SetVisibility(projected and not paused and 4 or 2)
        if projected then self.widget:SetPositionInViewport(screen,true)end
        return projected and not paused
    end
    return s
end
return M
