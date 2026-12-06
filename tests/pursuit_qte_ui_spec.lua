return function(U,Colors)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local record={};local valid=function(o)return type(o)=='string'or(type(o)=='table'and o.ok~=false) end
        local input={}
        local icon={
            SetPBZInputAction=function(_,action)eq(action,input);record.glyph=true end,
            SetVisibility=function(_,value)record.glyphVisibility=value end,
            SetRenderOpacity=function(_,value)record.glyphOpacity=value end,
        }
        local function layer(name)
            return {
                SetVisibility=function(_,value)record[name..'Visibility']=value end,
                SetDesiredSizeInViewport=function()end,SetAlignmentInViewport=function()end,
                AddToPlayerScreen=function(_,z)record[name..'Z']=z;return true end,
                SetPositionInViewport=function(_,p,removeDPI)
                    record[name..'X']=p.X;record[name..'Y']=p.Y;eq(removeDPI,true)
                end,
                RemoveFromParent=function()record[name..'Removed']=true end,
            }
        end
        local widget=layer('glyphLayer')
        local timer={Font={},SetJustification=function()end,SetShadowColorAndOpacity=function(_,v)record.timerShadow=v end,
            SetColorAndOpacity=function(_,v)record.timerColor=v.SpecifiedColor end,
            SetShadowOffset=function()end,
            SetVisibility=function(_,value)record.timerVisibility=value end,
            SetText=function(_,value)record.remaining=value end}
        FText=function(value)return value end
        FName=function(name)return name end
        EObjectFlags={RF_Transient=0}
        local tint={SetBrushColor=function()end,SetPadding=function()end,SetContent=function(_,child)eq(child,icon)end,
            SetContentColorAndOpacity=function(_,v)record.glyphColor=v end}
        StaticConstructObject=function(class)
            if class=='/Script/UMG.WidgetTree'then return {}end
            if class=='/Script/UMG.CanvasPanel'then
                return {AddChildToCanvas=function(_,child)
                    eq(child==tint or child==timer,true);return {SetPosition=function()end,SetAlignment=function()end,SetSize=function()end}
                end}
            end
            if class=='/Script/UMG.TextBlock'then return timer end
            if class=='/Script/UMG.Border'then return tint end
            eq(class,'/Game/PBZContent/UI/Foundation/Widgets/InputActionWidget.InputActionWidget_C')
            return icon
        end
        local pc={ProjectWorldLocationToScreen=function(_,p,out,relative)eq(p.Z,400);eq(relative,true);out.X=800;out.Y=450;return record.project~=false end}
        local actor={K2_GetActorLocation=function()record.k2=true;return {X=1,Y=2,Z=300}end}
        local n={valid=valid,resolve=function(o)return o and o.object end,log=function()end}
        n.find=function(path)
            if path=='/Script/UMG.Default__WidgetBlueprintLibrary'then return {Create=function(_,_,class)
                eq(class,'/Script/UMG.UserWidget');return widget
            end}end
            if path=='/Script/UMG.Default__WidgetLayoutLibrary'then return {GetViewportSize=function(_,controller)eq(controller,pc);return {X=1920,Y=1080}end}end
            return path
        end
        local c={pc=pc,scope='world',now=1};local w={target={object=actor},untilTime=2}
        local palette=Colors.new('fixture',function()end,function()end)
        return U.new(n,palette),n,c,w,input,record,timer,palette
    end
    test('只调用反射K2_GetActorLocation，正确投影并绑定原生图标',function()
        local u,n,c,w,i,r=setup();eq(u:update(c,w,i,false),true)
        eq(r.k2,true);eq(r.glyph,true);eq(r.glyphLayerX,800);eq(r.glyphLayerY,450);eq(r.glyphLayerVisibility,4);eq(r.remaining,'1.0')
        eq(r.glyphLayerZ,10);eq(r.timerVisibility,4);eq(r.glyphOpacity,1)
        c.now=1.55;eq(u:update(c,w,i,false),true);eq(r.remaining,'0.5')
    end)
    test('追击图标和倒计时颜色热更保持按键与倒计时控件',function()
        local u,n,c,w,i,r,t,palette=setup();u:update(c,w,i,false)
        local widget=u.widget
        palette.update=function()end
        palette.values.qteGlyph={R=.2,G=.3,B=.4,A=.5}
        palette.values.qteTimer={R=.9,G=.1,B=.2,A=.6}
        palette.values.qteShadow={R=.1,G=.1,B=.1,A=.8}
        u.lastColors=nil;u:update(c,w,i,false)
        eq(u.widget,widget);eq(r.glyphColor,palette.values.qteGlyph)
        eq(r.timerColor,palette.values.qteTimer);eq(r.timerShadow,palette.values.qteShadow)
        eq(r.remaining,'1.0');eq(r.glyph,true)
    end)
    test('投影失败或暂停隐藏，控件删除清除所有者',function()
        local u,n,c,w,i,r=setup();r.project=false;eq(u:update(c,w,i,false),false);eq(r.glyphLayerVisibility,2)
        r.project=true;eq(u:update(c,w,i,true),false);eq(r.glyphLayerVisibility,2)
        u:remove();eq(r.glyphLayerRemoved,true);eq(u.widget,nil);eq(u.window,nil)
    end)
    test('失效目标删除控件，不保留伪可见窗口',function()
        local u,n,c,w,i,r=setup();w.target.object=nil
        eq(u:update(c,w,i,false),false);eq(r.glyphLayerRemoved,nil);eq(u.widget,nil)
    end)
    test('提前亮按键，收招开始倒计时且保留原按键控件',function()
        local u,n,c,w,i,r=setup();w.untilTime=nil
        eq(u:update(c,w,i,false),true);eq(r.glyph,true);eq(r.remaining,nil)
        local glyph=u.widget;c.now=3;w.untilTime=4
        eq(u:update(c,w,i,false),true);eq(u.widget,glyph);eq(u.serial,1);eq(r.remaining,'1.0')
    end)
    return rows,count
end
