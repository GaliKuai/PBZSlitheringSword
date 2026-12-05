-- 0.2.21-auto-stance-dev. Slithering Sword automatic stance lock.
local dir=assert(debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])'))
local cfg=dofile(dir..'config.lua').load(dir..'../config.json')
local Native=dofile(dir..'pursuit_native.lua').new(cfg)
local Core=dofile(dir..'core.lua');local core=Core.new(cfg)
local Bridge=dofile(dir..'bridge.lua')
local validation=dofile(dir..'pursuit_validation.lua').new(Native,Core,Bridge,cfg)
local protection=dofile(dir..'pursuit_protection.lua').new(Native,dofile(dir..'spec_bridge.lua'))
local window=dofile(dir..'counter_window.lua').new(Native,Core,Bridge,cfg,protection)
local counter=dofile(dir..'counter_native.lua').new(Native,window)
local stance=dofile(dir..'stance_lock.lua').new(Native,core)
local dodge=dofile(dir..'elegant_dodge.lua').new(Native,function(ability)stance:dodgeStarted(ability)end)
local prompt=dofile(dir..'counter_prompt.lua').new(Native)
local qteUI=dofile(dir..'pursuit_qte_ui.lua').new(Native)
local qte=dofile(dir..'pursuit_qte.lua').new(Native,window,qteUI)
local hud=dofile(dir..'hud.lua').new(Native,cfg)
RegisterKeyBind(Key.F8,function()
    ExecuteInGameThread(function()
        local ok,why=pcall(function()qte:preview(Native.context())end)
        if not ok then qte:fail(nil,why)end
    end)
end)
RegisterKeyBind(Key.F9,function()
    ExecuteInGameThread(function()
        local ok,err=pcall(function()
            local c=Native.context()
            if window.armed then Native.log('F9 window choice retired; use original execution action')else validation:request(c)end
        end)
        if not ok then Native.log('VALIDATION failed: '..tostring(err))end
    end)
end)
local function armCounterTest(oneSegment)
    ExecuteInGameThread(function()
        local ok,err=pcall(function()
            assert(counter:install(),'borrowed-force hooks unavailable; equip soft sword and retry')
            window:arm(Native.context(),oneSegment)
        end)
        if not ok then Native.log('WINDOW arm failed: '..tostring(err))end
    end)
end
RegisterKeyBind(Key.F10,function()armCounterTest(false)end)
RegisterKeyBind(Key.F10,{ModifierKey.SHIFT},function()armCounterTest(true)end)
local idleFrames=0
local scope,signature,attempts,counterSignature,stanceError=nil,nil,0,nil,nil
LoopInGameThreadWithDelay(50,function()
    if not window.armed and not validation.active and not stance.rawGuard and not core.locked then
        idleFrames=idleFrames+1;if idleFrames<4 then return end;idleFrames=0
    end
    local c
    local ok,err=pcall(function()
        c=Native.context()
        protection:update(c)
        if window.armed then window:update(c)end
        Native.update(c)
    end)
    if not ok then Native.log('WINDOW update failed: '..tostring(err));window:clear('update failed',c)end
    local stanceOK,stanceWhy=pcall(function()stance:update(c,not c and not ok and err or nil)end)
    if not stanceOK and tostring(stanceWhy)~=stanceError then
        stanceError=tostring(stanceWhy)
        Native.log('STANCE update failed: '..stanceError)
        pcall(function()stance:unlock('update_error',true,true,stanceError)end)
    end
    local qteOK,qteWhy=pcall(function()qte:update(c)end)
    if not qteOK then pcall(function()qte:fail(c,qteWhy)end)end
    if not prompt.failed then
        local shown,why=pcall(function()prompt:update(c,window:prompt(c),window.core and window.core.window~=nil)end)
        if not shown then prompt.failed=true;Native.log('WINDOW prompt failed; event logic retained: '..tostring(why));pcall(function()prompt:remove()end)end
    end
    if not hud.failed then
        local drawn,why=pcall(function()
            local state=window.armed and window.core or validation.last and c and validation.last.scope==c.scope and validation.last.core or core
            state.testMeter=window.armed or(state~=core)
            hud:update(c,state)
        end)
        if not drawn then hud.failed=true;Native.log('HUD failed; event logic retained: '..tostring(why));pcall(function()hud:remove()end)end
    end
end)
local startupOK,startupWhy=pcall(Native.install) -- bind equipment before the first player loads
if not startupOK then Native.log('Startup hooks deferred: '..tostring(startupWhy))end
LoopInGameThreadWithDelay(1000,function()
    local ok,err=pcall(function()
        local c=Native.context()
        if not c then dodge:reset();Native.update(nil);return end
        if scope~=c.scope then
            Native.restore(c)
            dodge:reset()
            stance:trackScope(c)
            if core.scope~=c.scope then
                core:reset('scope changed',c.scope)
                core.now=c.now
                core:setLB(stance.rawGuard)
            end
            scope=c.scope;signature=nil;attempts=0
        end
        Native.update(c)
        if not stance.ready or not stance.breakHookReady then
            local installed,why=pcall(function()stance:install()end)
            if not installed and stanceError~=tostring(why) then
                stanceError=tostring(why)
                Native.log('STANCE hook retry: '..stanceError)
            end
        end
        if not dodge.ready then
            local installed,why=pcall(function()dodge:install()end)
            if not installed and dodge.lastInstallError~=tostring(why) then
                dodge.lastInstallError=tostring(why)
                Native.log('DODGE hook retry: '..dodge.lastInstallError)
            end
        end
        if attempts>=30 then return end
        attempts=attempts+1
        local hooks=Native.install()
        local counterOK,counterReady=pcall(function()return counter:install()end)
        local counterStatus=tostring(counterOK)..'/'..tostring(counterReady)
        if counterStatus~=counterSignature then
            counterSignature=counterStatus
            Native.log('COUNTER hook preflight ok='..tostring(counterOK)..' registered='..tostring(counterReady)..'; triggering still unverified')
        end
        local edge,known,why=Native.profile(c)
        local status=tostring(hooks)..'/'..tostring(known)..'/'..tostring(edge and edge.id)..'/'..tostring(why)
        if signature~=status then
            signature=status
            Native.log('PREFLIGHT hooks='..tostring(hooks)..' equipment_resolved='..tostring(known)..' weapon='..tostring(edge and edge.id)..' reason='..tostring(why))
            local d=Native.diagnostics;local s=d.slot or{}
            Native.log('EQUIPMENT slots='..tostring(d.slots)..' backpack='..tostring(d.backpackSlots)..' getter='..tostring(d.getterAccepted)..' index='..tostring(s.index)..' id='..tostring(s.id)..' kind='..tostring(s.kind)..' config='..tostring(s.config))
            if edge then Native.log('PROFILE type='..edge.type..' source='..edge.source.path..' execution='..edge.execution.path..' executed='..tostring(edge.executed and edge.executed.path))end
        end
        if hooks and known then attempts=30 end
    end)
    if not ok then Native.log('PREFLIGHT failed; gameplay remains gated: '..tostring(err));attempts=30 end
    return false
end)
Native.log('0.2.21-auto-stance-dev loaded; holding the native stance for one second locks it')
