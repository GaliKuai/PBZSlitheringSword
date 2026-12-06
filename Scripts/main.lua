-- 0.2.60-pursuit-force-interrupt-dev
local dir=assert(debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])'))
local cfg=dofile(dir..'config.lua').load(dir..'../config.json')
local Native=dofile(dir..'pursuit_native.lua').new(cfg)
local Core=dofile(dir..'core.lua');local core=Core.new(cfg)
local Bridge=dofile(dir..'bridge.lua')
local validation=dofile(dir..'pursuit_validation.lua').new(Native,Core,Bridge,cfg)
local protection=dofile(dir..'pursuit_protection.lua').new(Native,dofile(dir..'spec_bridge.lua'))
local red=dofile(dir..'red.lua').new(Native,protection)
local window=dofile(dir..'counter_window.lua').new(Native,Core,Bridge,cfg,protection,core,red)
local blue=dofile(dir..'blue.lua').new(Native,window)
local Equipment=dofile(dir..'hud_equipment.lua')
local gold=dofile(dir..'gold.lua').new(Native,core,window,blue,Equipment)
local momentum=dofile(dir..'momentum.lua').new(Native,core)
local counter=dofile(dir..'counter_native.lua').new(Native,window,function(ability,result)
    momentum:guard(ability,result)
end,function(context)
    red:observeDanceBullet(context)
end)
local stance=dofile(dir..'stance_lock.lua').new(Native,core,function(c,held) gold:guard(c,held) end)
local dodge=dofile(dir..'elegant_dodge.lua').new(Native,function(ability)stance:dodgeStarted(ability)end)
local prompt=dofile(dir..'counter_prompt.lua').new(Native)
local qteUI=dofile(dir..'pursuit_qte_ui.lua').new(Native)
local qte=dofile(dir..'pursuit_qte.lua').new(Native,window,qteUI,function(callback)
    if EngineTickAvailable then ExecuteInGameThread(callback,EGameThreadMethod.EngineTick)
    else ExecuteInGameThread(callback) end
end)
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
            if window.testTier or window.cast or window.core and window.core.window then
                Native.log('F9 unavailable during a counter or pursuit window')
            else validation:request(c)end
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
local scope,signature,attempts,counterSignature,stanceError,counterReady=nil,nil,0,nil,nil,false
local dodgePollError
local function pollStanceDodge()
    if not stance:watchDodge() or red.dance then return end
    local ok,why=pcall(stance.pollDodge,stance)
    if not ok and tostring(why)~=dodgePollError then
        dodgePollError=tostring(why)
        Native.log('STANCE dodge input failed: '..dodgePollError)
    end
end
if EngineTickAvailable and LoopInGameThreadAfterFrames then
    LoopInGameThreadAfterFrames(1,pollStanceDodge)
else
    LoopInGameThreadWithDelay(16,pollStanceDodge)
end
LoopInGameThreadWithDelay(50,function()
    if not window.armed and not blue.binding and not gold:hasWork() and not validation.active
        and not stance.rawGuard and not core.locked then
        idleFrames=idleFrames+1;if idleFrames<4 then return end;idleFrames=0
    end
    local c
    local ok,err=pcall(function()
        c=Native.context()
        gold:update(c)
        protection:update(c)
        if window.armed then window:update(c)end
        red:update(c,window)
        Native.update(c)
    end)
    if not ok then Native.log('WINDOW update failed: '..tostring(err));window:clear('update failed',c)end
    local blueOK,blueWhy=pcall(function()blue:update(c)end)
    if not blueOK and tostring(blueWhy)~=blue.updateError then
        blue.updateError=tostring(blueWhy)
        Native.log('BLUE update failed: '..blue.updateError)
    end
    local stanceOK,stanceWhy=pcall(function()
        stance:update(c,not c and not ok and err or nil,red.dance~=nil)
    end)
    if not stanceOK and tostring(stanceWhy)~=stanceError then
        stanceError=tostring(stanceWhy)
        Native.log('STANCE update failed: '..stanceError)
        pcall(function()stance:unlock('update_error',true,true,stanceError)end)
    end
    local liveOK,liveWhy=pcall(function()
        local playerScope=c and c.alive and c.scope or nil
        if core.scope~=playerScope or playerScope and c.now<core.now then
            if window.armed then window:clear('live scope reset',c) end
            core:reset('live scope reset',playerScope)
            if playerScope then
                core.now=c.now
                core:setLB(stance.rawGuard)
            end
        end
        if playerScope and counterReady and not validation.active then
            window:enableLive(c)
        end
    end)
    if not liveOK and liveWhy~=window.liveError then
        window.liveError=liveWhy
        Native.log('MOMENTUM update failed: '..tostring(liveWhy))
    end
    local qteOK,qteWhy=pcall(function()qte:update(c)end)
    if not qteOK then pcall(function()qte:fail(c,qteWhy)end)end
    if not prompt.failed then
        local shown,why=pcall(function()prompt:update(c,window:prompt(c),window.core and window.core.window~=nil)end)
        if not shown then prompt.failed=true;Native.log('WINDOW prompt failed; event logic retained: '..tostring(why));pcall(function()prompt:remove()end)end
    end
    if not hud.failed then
        local drawn,why=pcall(function()
            local state=gold:activeState() or blue:activeState() or window.testTier and window.core or validation.active and validation.last
                and c and validation.last.scope==c.scope and validation.last.core or core
            state.testMeter=state~=core
            hud:update(c,state,blue.binding)
        end)
        if not drawn then hud.failed=true;Native.log('HUD failed; event logic retained: '..tostring(why));pcall(function()hud:remove()end)end
    end
end)
local startupOK,startupWhy=pcall(Native.install) -- bind equipment before the first player loads
if not startupOK then Native.log('Startup hooks deferred: '..tostring(startupWhy))end
LoopInGameThreadWithDelay(1000,function()
    local ok,err=pcall(function()
        local c=Native.context()
        if not c then dodge:reset();momentum:release();Native.update(nil);return end
        if scope~=c.scope then
            Native.restore(c)
            dodge:reset()
            scope=c.scope;signature=nil;attempts=0
        end
        Native.update(c)
        if not stance.ready or not stance.breakHookReady or not stance.dodgeHooksReady then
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
        local momentumOK,momentumWhy=pcall(function()
            if not momentum.ready then momentum:install() end
            momentum:syncPassive(c)
        end)
        if not red.ready or not red.executionReady then
            local redOK,redWhy=pcall(function()red:install(window,core)end)
            if not redOK and redWhy~=red.installError then
                red.installError=redWhy
                Native.log('RED install failed: '..tostring(redWhy))
            end
        end
        if not blue.ready then
            local blueOK,blueWhy=pcall(function()blue:install()end)
            if not blueOK and tostring(blueWhy)~=blue.installError then
                blue.installError=tostring(blueWhy)
                Native.log('BLUE install failed: '..blue.installError)
            end
        end
        if not gold.ready then
            local goldOK,goldWhy=pcall(function()gold:install()end)
            if not goldOK and tostring(goldWhy)~=gold.installError then
                gold.installError=tostring(goldWhy)
                Native.log('GOLD install failed: '..gold.installError)
            end
            window.goldReady=gold.ready
        end
        local calculationOK,calculationWhy=pcall(gold.sync,gold,c)
        if not calculationOK and tostring(calculationWhy)~=gold.subscriptionError then
            gold.subscriptionError=tostring(calculationWhy)
            Native.log('GOLD native calculation subscription failed: '..gold.subscriptionError)
        end
        if not momentumOK and momentumWhy~=momentum.syncError then
            momentum.syncError=momentumWhy
            Native.log('MOMENTUM passive or hook setup failed: '..tostring(momentumWhy))
        end
        if attempts>=30 and counterReady then return end
        attempts=attempts+1
        local hooks=Native.install()
        local counterOK,counterResult=pcall(function()return counter:install()end)
        counterReady=counterOK and counterResult==true
        local counterStatus=tostring(counterOK)..'/'..tostring(counterResult)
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
Native.log('0.2.60-pursuit-force-interrupt-dev loaded')
