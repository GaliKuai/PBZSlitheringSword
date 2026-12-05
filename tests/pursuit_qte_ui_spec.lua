return function(U)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local record={};local valid=function(o)return type(o)=='string'or(type(o)=='table'and o.ok~=false) end
        local input={};local animation={GetEndTime=function()return 1 end}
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
        local countdown=layer('countdown')
        countdown.InputActionWidget={SetVisibility=function(_,value)record.originalGlyphVisibility=value end}
        countdown.AI_ExecutePointTriggerCountdownStart=animation
        countdown.PlayAnimation=function(_,a,start,loops,mode,rate)eq(a,animation);record.rate=rate end
        FName=function(name)return name end
        EObjectFlags={RF_Transient=0}
        StaticConstructObject=function(class)
            if class=='/Script/UMG.WidgetTree'then return {}end
            if class=='/Script/UMG.CanvasPanel'then
                return {AddChildToCanvas=function(_,child)
                    eq(child,icon);return {SetPosition=function()end,SetAlignment=function()end,SetSize=function()end}
                end}
            end
            eq(class,'/Game/PBZContent/UI/Foundation/Widgets/InputActionWidget.InputActionWidget_C')
            return icon
        end
        local pc={ProjectWorldLocationToScreen=function(_,p,out,relative)eq(p.Z,400);eq(relative,true);out.X=800;out.Y=450;return record.project~=false end}
        local actor={K2_GetActorLocation=function()record.k2=true;return {X=1,Y=2,Z=300}end}
        local n={valid=valid,resolve=function(o)return o and o.object end,log=function()end}
        n.find=function(path)
            if path=='/Script/UMG.Default__WidgetBlueprintLibrary'then return {Create=function(_,_,class)
                if class=='/Script/UMG.UserWidget'then return widget end
                eq(class,'/PBZCombatAsset/Config/WG_ExecutePoint_ShachiWeapon.WG_ExecutePoint_ShachiWeapon_C');return countdown
            end}end
            if path=='/Script/UMG.Default__WidgetLayoutLibrary'then return {GetViewportSize=function(_,controller)eq(controller,pc);return {X=1920,Y=1080}end}end
            return path
        end
        local c={pc=pc,scope='world',now=1};local w={target={object=actor},untilTime=2}
        return U.new(n),n,c,w,input,record,countdown
    end
    test('只调用反射K2_GetActorLocation，正确投影并绑定原生图标',function()
        local u,n,c,w,i,r=setup();eq(u:update(c,w,i,false),true)
        eq(r.k2,true);eq(r.glyph,true);eq(r.glyphLayerX,800);eq(r.glyphLayerY,450);eq(r.glyphLayerVisibility,4);eq(r.rate,1)
        eq(r.glyphLayerZ,10);eq(r.countdownZ,9);eq(r.countdownX,800);eq(r.countdownY,450)
        eq(r.originalGlyphVisibility,1);eq(r.glyphOpacity,1)
    end)
    test('投影失败或暂停隐藏，控件删除清除所有者',function()
        local u,n,c,w,i,r=setup();r.project=false;eq(u:update(c,w,i,false),false);eq(r.glyphLayerVisibility,2)
        r.project=true;eq(u:update(c,w,i,true),false);eq(r.glyphLayerVisibility,2)
        u:remove();eq(r.glyphLayerRemoved,true);eq(r.countdownRemoved,true);eq(u.widget,nil);eq(u.window,nil)
    end)
    test('五秒预览立即显示中央原生图标，不播放拉长的倒计时',function()
        local u,n,c,w,i,r,widget=setup();w.untilTime=6;r.project=false
        widget.AI_ExecutePointTriggerCountdownStart=nil
        eq(u:update(c,w,i,false,true),true);eq(r.glyphLayerX,960);eq(r.glyphLayerY,486);eq(r.rate,nil)
        eq(r.glyph,true);eq(r.glyphVisibility,4);eq(r.glyphOpacity,1);eq(r.countdownZ,nil)
    end)
    test('失效目标删除控件，不保留伪可见窗口',function()
        local u,n,c,w,i,r=setup();w.target.object=nil
        eq(u:update(c,w,i,false),false);eq(r.glyphLayerRemoved,true);eq(u.widget,nil)
    end)
    test('提前亮按键，收招开始倒计时且保留原按键控件',function()
        local u,n,c,w,i,r=setup();w.untilTime=nil
        eq(u:update(c,w,i,false),true);eq(r.glyph,true);eq(r.countdownZ,nil)
        local glyph=u.widget;c.now=3;w.untilTime=4
        eq(u:update(c,w,i,false),true);eq(u.widget,glyph);eq(u.serial,1);eq(r.rate,1)
    end)
    return rows,count
end
