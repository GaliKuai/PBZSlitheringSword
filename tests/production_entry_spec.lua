return function(source,Logging,Recovery)
    local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local c={alive=true,scope='player',now=1}
    local loaded,calls,loops,output,keys,gameQueue,objects,createdArgs={},{},{},{},{},{},{},{}
    local function object(name)
        local s={scope=c.scope,now=1,mode='purple',energy=50,armed=name=='counter_window',
            ready=true,executionReady=true,breakHookReady=true,dodgeHooksReady=true}
        for _,method in ipairs({'install','update','restore','reset','release','sync','syncPassive',
            'enableLive','clear','setLB','remove','unlock'})do
            s[method]=function()local key=name..'.'..method;calls[key]=(calls[key]or 0)+1;return true end
        end
        s.context=function()return c end
        s.preparePreview=function(_,context,direction)
            eq(context,c);calls.previewDirection=direction
            if c.missingAnimation then return end
            return function()calls.previewPlayed=(calls.previewPlayed or 0)+1;return true end
        end
        s.activeState=function()end;s.hasWork=function()return false end;s.watchDodge=function()return false end
        s.profile=function()error('production must not poll equipment only for diagnostics')end
        objects[name]=s
        return s
    end
    local env=setmetatable({
        dofile=function(path)
            local name=assert(path:match('([^/]+)%.lua$'));loaded[name]=true
            if name=='config' then return {load=function()return {}end} end
            if name=='logging' then return Logging end
            if name=='ui_recovery' then return Recovery end
            return {new=function(...)createdArgs[name]={...};return object(name)end}
        end,
        Key={F6='F6',F7='F7',F8='F8'},
        RegisterKeyBind=function(key,callback)assert(not keys[key]);keys[key]=callback end,
        ExecuteInGameThread=function(callback)gameQueue[#gameQueue+1]=callback end,
        LoopInGameThreadWithDelay=function(delay,callback)loops[delay]=callback end,
        print=function(message)output[#output+1]=message end,
        EngineTickAvailable=false,
    },{__index=_G})
    assert(load(source,'@fixture/Scripts/main.lua','t',env))()
    eq(createdArgs.dodge_tuning[1]:match('ProjectPBZ/Content/Paks/~mods/PBZSlitheringDodge.txt$')~=nil,true)
    eq(createdArgs.dodge_tuning[2],objects.pursuit_native.log)
    eq(createdArgs.elegant_dodge[2],objects.dodge_tuning)
    eq(createdArgs.stance_dodge[4],objects.dodge_tuning)
    eq(createdArgs.dodge_trace[1],objects.pursuit_native)
    eq(createdArgs.dodge_trace[2],objects.stance_lock)
    eq(createdArgs.stance_dodge[5],objects.dodge_trace)
    eq(createdArgs.dodge_pose[1],objects.pursuit_native)
    eq(createdArgs.dodge_pose[2],objects.stance_lock)
    eq(createdArgs.stance_dodge[6],objects.dodge_pose)
    eq(calls['dodge_tuning.update'],1)
    -- Invoke the production closure with all earlier branches clear. A stubbed
    -- stance module alone cannot catch a misspelled native dependency here.
    local busy=objects.stance_lock.selectionBusy
    eq(busy(),false)
    objects.pursuit_native.pursuit={};eq(busy(),false)
    objects.pursuit_native.pursuit.pending={};eq(busy(),true)
    objects.pursuit_native.pursuit.pending=nil;eq(busy(),false)
    objects.counter_window.cast={};eq(busy(),true);objects.counter_window.cast=nil
    objects.core.window={};eq(busy(),true);objects.core.window=nil
    objects.core.selection={};eq(busy(),true);objects.core.selection=nil
    objects.red.dance={};eq(busy(),true);objects.red.dance=nil
    eq(busy(),false)
    loops[1000]();loops[50]();loops[16]()
    eq(loaded.pursuit_validation,nil);eq(loaded.counter_prompt,nil)
    for _,name in ipairs({'red','blue','gold','counter_window','pursuit_qte','stance_lock','hud'})do
        assert(calls[name..'.update']==1,name..' update missing; '..table.concat(output,' | '));count=count+1
    end
    eq(calls['momentum.syncPassive'],1)
    eq(calls['counter_window.enableLive'],1);eq(#output,1)
    eq(loaded.stance_sidestep,nil)
    eq(calls['elegant_dodge.install'],nil)
    keys.F6();eq(calls.previewPlayed,nil);gameQueue[1]();eq(calls.previewDirection,'left');eq(calls.previewPlayed,1)
    keys.F7();gameQueue[2]();eq(calls.previewDirection,'right');eq(calls.previewPlayed,2)
    c.alive=false;keys.F6();gameQueue[3]();eq(calls.previewPlayed,2)
    eq(output[#output]:find('KEY failed side=left',1,true)~=nil,true)
    c.alive=true;c.missingAnimation=true;keys.F7();gameQueue[4]();eq(calls.previewPlayed,2)
    eq(output[#output]:find('preparation failed',1,true)~=nil,true)
    c.missingAnimation=false;keys.F8();gameQueue[5]();eq(calls.previewDirection,'right');eq(calls.previewPlayed,3)
    local polled=calls['dodge_tuning.update']
    objects.pursuit_native.context=function()return nil end
    loops[1000]();eq(calls['dodge_tuning.update'],polled+1)
    return {{name='生产入口实际调用架势占用判断，隔离QTE及预览调度并保留错误诊断',passed=true}},count
end
