return function(source,Logging,Recovery)
    local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local c={alive=true,scope='player',now=1,holdingSword=false}
    local pursuitPathsReady=false
    local loaded,calls,loops,output,keys,gameQueue,objects,createdArgs={},{},{},{},{},{},{},{}
    local function object(name)
        local s={scope=c.scope,now=1,mode='purple',energy=50,armed=name=='counter_window',
            ready=true,executionReady=true,breakHookReady=true,dodgeHooksReady=true}
        for _,method in ipairs({'install','update','restore','reset','release','sync','syncPassive',
            'enableLive','clear','setLB','remove','unlock'})do
            s[method]=function()
                local key=name..'.'..method
                calls[key]=(calls[key]or 0)+1
                if name=='pursuit_native' and method=='install' then return pursuitPathsReady end
                return true
            end
        end
        s.context=function()return c end
        s.softSword=function(context)return context.holdingSword end
        s.activeState=function()end;s.hasWork=function()return false end;s.watchDodge=function()return false end
        s.profile=function()error('production must not poll equipment only for diagnostics')end
        objects[name]=s
        return s
    end
    local env=setmetatable({
        dofile=function(path)
            local name=assert(path:match('([^/]+)%.lua$'));loaded[name]=true
            if name=='config' then return {load=function()return {}end,loadMenu=function(cfg,path)
                eq(path:match('ProjectPBZ/Content/Paks/~mods/PBZSlitheringSword.txt$')~=nil,true)
                cfg.menuLoaded=true
            end} end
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
    local version=assert(source:match('^%-%- ([^\r\n]+)'))
    eq(output[1]:find(version..' loaded',1,true)~=nil,true)
    eq(createdArgs.dodge_tuning[1]:match('ProjectPBZ/Content/Paks/~mods/PBZSlitheringDodge.txt$')~=nil,true)
    eq(createdArgs.dodge_tuning[2],objects.pursuit_native.log)
    eq(loaded.pursuit_trace,nil)
    eq(objects.pursuit_native.trace,nil)
    eq(createdArgs.ultimate_choice[1],objects.pursuit_native)
    eq(createdArgs.core[1].menuLoaded,true)
    eq(createdArgs.ultimate_choice[2],objects.core)
    eq(createdArgs.ultimate_choice[3],objects.counter_window)
    eq(objects.counter_window.ultimate,objects.ultimate_choice)
    eq(objects.red.ultimate,objects.ultimate_choice)
    eq(createdArgs.elegant_dodge[2],objects.dodge_tuning)
    eq(createdArgs.stance_dodge[4],objects.dodge_tuning)
    eq(createdArgs.dodge_pose[1],objects.pursuit_native)
    eq(createdArgs.dodge_pose[2],objects.stance_lock)
    eq(createdArgs.stance_dodge[5],objects.dodge_pose)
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
    local native,red,counter=objects.pursuit_native,objects.red,objects.counter_native
    red.ready=false;red.executionReady=false;red.ultimateReady=false
    red.install=function(self)
        calls['red.install']=(calls['red.install'] or 0)+1
        if not c.holdingSword then error('sword ability asset is not loaded') end
        self.ready=true;self.executionReady=true;self.ultimateReady=true
    end
    counter.install=function()
        calls['counter_native.install']=(calls['counter_native.install'] or 0)+1
        return c.holdingSword
    end
    for _=1,2 do loops[1000]() end
    eq(calls['pursuit_native.install'],3)
    pursuitPathsReady=true
    for _=1,33 do loops[1000]() end
    eq(calls['pursuit_native.install'],4)
    eq(calls['red.install'],nil);eq(calls['counter_native.install'],nil)
    eq(calls['momentum.syncPassive'],35);eq(calls['gold.sync'],35);eq(#output,1)
    c.holdingSword=true;c.alive=false
    loops[1000]()
    eq(calls['red.install'],nil);eq(calls['counter_native.install'],nil)
    c.alive=true
    loops[1000]();loops[50]();loops[16]()
    eq(calls['red.install'],1);eq(calls['counter_native.install'],1)
    eq(loaded.pursuit_validation,nil);eq(loaded.counter_prompt,nil)
    for _,name in ipairs({'red','blue','gold','counter_window','pursuit_qte','stance_lock','hud'})do
        assert(calls[name..'.update']==1,name..' update missing; '..table.concat(output,' | '));count=count+1
    end
    eq(calls['momentum.syncPassive'],37)
    eq(calls['counter_window.enableLive'],1);eq(#output,1)
    eq(calls['ultimate_choice.update'],1)
    eq(loaded.stance_sidestep,nil)
    eq(calls['elegant_dodge.install'],nil)
    eq(next(keys),nil);eq(loaded.dodge_trace,nil);eq(#gameQueue,0)
    c.holdingSword=false
    loops[1000]()
    eq(calls['red.install'],1);eq(calls['counter_native.install'],1)
    eq(calls['momentum.syncPassive'],38);eq(calls['gold.sync'],38);eq(#output,1)
    c.holdingSword=true
    loops[1000]()
    eq(calls['red.install'],1);eq(calls['counter_native.install'],1)
    red.ready=false
    local registerRed=red.install
    red.install=function()error('fixture hook ABI changed')end
    loops[1000]();loops[1000]()
    eq(#output,2);eq(output[2]:find('fixture hook ABI changed',1,true)~=nil,true)
    red.install=registerRed
    loops[1000]()
    eq(red.ready,true);eq(calls['red.install'],2)
    c.scope='next-region';c.holdingSword=false
    loops[1000]()
    eq(calls['pursuit_native.install'],5);eq(calls['counter_native.install'],1)
    c.holdingSword=true
    loops[1000]()
    eq(calls['counter_native.install'],2);eq(#output,2)
    local polled=calls['dodge_tuning.update']
    native.context=function()return nil end
    loops[1000]();eq(calls['dodge_tuning.update'],polled+1)
    return {{name='生产入口无灵蛇时暂停剑舞和反击初始化，持剑后恢复且切刀后继续清理',passed=true}},count
end
