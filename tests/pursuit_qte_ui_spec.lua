return function(U)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local record={};local valid=function(o)return type(o)=='table'and o.ok~=false end
        local input={};local animation={GetEndTime=function()return 1 end}
        local widget={InputActionWidget={
                SetPBZInputAction=function(_,action)eq(action,input);record.glyph=true end,
                SetVisibility=function(_,value)record.glyphVisibility=value end,
                SetRenderOpacity=function(_,value)record.glyphOpacity=value end,
            },AI_ExecutePointTriggerCountdownStart=animation,
            SetVisibility=function(_,value)record.visibility=value end,SetDesiredSizeInViewport=function()end,SetAlignmentInViewport=function()end,
            AddToPlayerScreen=function()return true end,PlayAnimation=function(_,a,start,loops,mode,rate)eq(a,animation);record.rate=rate end,
            SetPositionInViewport=function(_,p,removeDPI)record.x=p.X;record.y=p.Y;eq(removeDPI,true)end,
            RemoveFromParent=function()record.removed=true end}
        local pc={ProjectWorldLocationToScreen=function(_,p,out,relative)eq(p.Z,400);eq(relative,true);out.X=800;out.Y=450;return record.project~=false end}
        local actor={K2_GetActorLocation=function()record.k2=true;return {X=1,Y=2,Z=300}end}
        local n={valid=valid,resolve=function(o)return o and o.object end,log=function()end}
        n.find=function(path)
            if path=='/Script/UMG.Default__WidgetBlueprintLibrary'then return {Create=function()return widget end}end
            if path=='/Script/UMG.Default__WidgetLayoutLibrary'then return {GetViewportSize=function(_,controller)eq(controller,pc);return {X=1920,Y=1080}end}end
            return {}
        end
        local c={pc=pc,scope='world',now=1};local w={target={object=actor},untilTime=2}
        return U.new(n),n,c,w,input,record,widget
    end
    test('只调用反射K2_GetActorLocation，正确投影并绑定原生图标',function()
        local u,n,c,w,i,r=setup();eq(u:update(c,w,i,false),true)
        eq(r.k2,true);eq(r.glyph,true);eq(r.x,800);eq(r.y,450);eq(r.visibility,4);eq(r.rate,1)
    end)
    test('投影失败或暂停隐藏，控件删除清除所有者',function()
        local u,n,c,w,i,r=setup();r.project=false;eq(u:update(c,w,i,false),false);eq(r.visibility,2)
        r.project=true;eq(u:update(c,w,i,true),false);eq(r.visibility,2)
        u:remove();eq(r.removed,true);eq(u.widget,nil);eq(u.window,nil)
    end)
    test('五秒预览立即显示中央原生图标，不播放拉长的倒计时',function()
        local u,n,c,w,i,r,widget=setup();w.untilTime=6;r.project=false
        widget.AI_ExecutePointTriggerCountdownStart=nil
        eq(u:update(c,w,i,false,true),true);eq(r.x,960);eq(r.y,486);eq(r.rate,nil)
        eq(r.glyph,true);eq(r.glyphVisibility,4);eq(r.glyphOpacity,1)
    end)
    test('失效目标删除控件，不保留伪可见窗口',function()
        local u,n,c,w,i,r=setup();w.target.object=nil
        eq(u:update(c,w,i,false),false);eq(r.removed,true);eq(u.widget,nil)
    end)
    return rows,count
end
