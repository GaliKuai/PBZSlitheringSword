return function(source,Logging,Recovery)
    local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local c={alive=true,scope='player',now=1}
    local loaded,calls,loops,output={},{},{},{}
    local function object(name)
        local s={scope=c.scope,now=1,mode='purple',energy=50,armed=name=='counter_window',
            ready=true,executionReady=true,breakHookReady=true,dodgeHooksReady=true}
        for _,method in ipairs({'install','update','restore','reset','release','sync','syncPassive',
            'enableLive','clear','setLB','remove','unlock'})do
            s[method]=function()local key=name..'.'..method;calls[key]=(calls[key]or 0)+1;return true end
        end
        s.context=function()return c end
        s.activeState=function()end;s.hasWork=function()return false end;s.watchDodge=function()return false end
        s.profile=function()error('production must not poll equipment only for diagnostics')end
        return s
    end
    local env=setmetatable({
        dofile=function(path)
            local name=assert(path:match('([^/]+)%.lua$'));loaded[name]=true
            if name=='config' then return {load=function()return {}end} end
            if name=='logging' then return Logging end
            if name=='ui_recovery' then return Recovery end
            return {new=function()return object(name)end}
        end,
        RegisterKeyBind=function()error('production must not register test keys')end,
        LoopInGameThreadWithDelay=function(delay,callback)loops[delay]=callback end,
        print=function(message)output[#output+1]=message end,
        EngineTickAvailable=false,
    },{__index=_G})
    assert(load(source,'@fixture/Scripts/main.lua','t',env))()
    loops[1000]();loops[50]();loops[16]()
    eq(loaded.pursuit_validation,nil);eq(loaded.counter_prompt,nil)
    for _,name in ipairs({'red','blue','gold','counter_window','pursuit_qte','stance_lock','hud'})do
        assert(calls[name..'.update']==1,name..' update missing; '..table.concat(output,' | '));count=count+1
    end
    eq(calls['momentum.syncPassive'],1)
    eq(calls['counter_window.enableLive'],1);eq(#output,1)
    return {{name='正式主入口无调试热键且保留实战模块调度',passed=true}},count
end
