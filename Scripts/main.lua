-- 1.0.1-test.1
local VERSION='1.0.1-test.1'
local dir=assert(debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])'))
local Config=dofile(dir..'config.lua')
local cfg=Config.load(dir..'../config.json')
Config.loadMenu(cfg,dir..'../../../../../../ProjectPBZ/Content/Paks/~mods/PBZSlitheringSword.txt')
local Native=dofile(dir..'pursuit_native.lua').new(cfg)
Native.log=dofile(dir..'logging.lua').new(print)
local pursuitCost=dofile(dir..'pursuit_cost.lua').new(Native)
Native.pursuitCost=pursuitCost
local resourceTrace=dofile(dir..'pursuit_resource_trace.lua').new(Native)
Native.resourceTrace=resourceTrace
Native.tracePursuitInput=function(c,event,detail)
    local ok,why=pcall(resourceTrace.input,resourceTrace,c,event,detail)
    if not ok then Native.log('PURSUIT DEBIT input read failed: '..tostring(why))end
end
local playCue=dofile(dir..'momentum_audio.lua').new(dir..'../Audio/MomentumAudio.dll',Native.log)
local palette=dofile(dir..'ui_colors.lua').new()
local Core=dofile(dir..'core.lua');local core=Core.new(cfg)
local Bridge=dofile(dir..'bridge.lua')
local protection=dofile(dir..'pursuit_protection.lua').new(Native,dofile(dir..'spec_bridge.lua'))
local red=dofile(dir..'red.lua').new(Native,protection,playCue)
local window=dofile(dir..'counter_window.lua').new(Native,Core,Bridge,cfg,protection,core,red)
local ultimate=dofile(dir..'ultimate_choice.lua').new(Native,core,window,playCue)
red.ultimate=ultimate;window.ultimate=ultimate
local blue=dofile(dir..'blue.lua').new(Native,window)
local Equipment=dofile(dir..'hud_equipment.lua')
local gold=dofile(dir..'gold.lua').new(Native,core,window,blue,Equipment,playCue)
local momentum=dofile(dir..'momentum.lua').new(Native,core,playCue)
local counter=dofile(dir..'counter_native.lua').new(Native,window,function(ability,result)
    momentum:guard(ability,result)
end,function(context)
    red:observeDanceBullet(context)
end)
local stance=dofile(dir..'stance_lock.lua').new(Native,core,function(c,held) gold:guard(c,held) end)
local dodgeTuning=dofile(dir..'dodge_tuning.lua').new(
    dir..'../../../../../../ProjectPBZ/Content/Paks/~mods/PBZSlitheringDodge.txt',Native.log)
dodgeTuning:update(0)
local dodge=dofile(dir..'elegant_dodge.lua').new(Native,dodgeTuning)
local dodgePose=dofile(dir..'dodge_pose.lua').new(Native,stance)
local nativeStanceDodge=dofile(dir..'stance_dodge.lua').new(Native,stance,dodge,dodgeTuning,dodgePose)
stance.nativeDodge=nativeStanceDodge
stance.selectionBusy=function()
    return window.cast~=nil or core.window~=nil or core.selection~=nil or Native.pursuit and Native.pursuit.pending~=nil
        or red.dance~=nil
end
local qteUI=dofile(dir..'pursuit_qte_ui.lua').new(Native,palette)
local qte=dofile(dir..'pursuit_qte.lua').new(Native,window,qteUI,function(callback)
    if EngineTickAvailable then ExecuteInGameThread(callback,EGameThreadMethod.EngineTick)
    else ExecuteInGameThread(callback) end
end)
local hud=dofile(dir..'hud.lua').new(Native,cfg,nil,nil,palette)
local Recovery=dofile(dir..'ui_recovery.lua')
local hudRecovery=Recovery.new(Native.log)
local idleFrames=0
local scope,counterSignature,stanceError,counterReady=nil,nil,nil,false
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
    if not window.armed and not blue.binding and not gold:hasWork()
        and not stance.rawGuard and not core.locked then
        idleFrames=idleFrames+1;if idleFrames<4 then return end;idleFrames=0
    end
    local c
    local ok,err=pcall(function()
        c=Native.context()
        pursuitCost:update(c)
        gold:update(c)
        protection:update(c)
        ultimate:update(c)
        if window.armed then window:update(c)end
        red:update(c,window)
        Native.update(c)
        local traceOK,traceWhy=pcall(resourceTrace.update,resourceTrace,c)
        if not traceOK then Native.log('PURSUIT DEBIT update failed: '..tostring(traceWhy))end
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
        if playerScope and counterReady then
            window:enableLive(c)
        end
    end)
    if not liveOK and liveWhy~=window.liveError then
        window.liveError=liveWhy
        Native.log('MOMENTUM update failed: '..tostring(liveWhy))
    end
    local qteOK,qteWhy=pcall(function()qte:update(c)end)
    if not qteOK then pcall(function()qte:fail(c,qteWhy)end)end
    hudRecovery:update(c,hud,function()
            local state=gold:activeState() or blue:activeState() or core
            hud:update(c,state,blue.binding)
    end)
end)
local startupOK,startupResult=pcall(Native.install) -- bind equipment before the first player loads
local pursuitReady=startupOK and startupResult==true
if not startupOK then Native.log('Startup hooks deferred: '..tostring(startupResult))end
LoopInGameThreadWithDelay(1000,function()
    local ok,err=pcall(function()
        dodgeTuning:update((dodgeTuning.checkedAt or 0)+1)
        local c=Native.context()
        if not c then dodge:reset();momentum:release();Native.update(nil);return end
        if scope~=c.scope then
            Native.restore(c)
            dodge:reset()
            scope=c.scope;pursuitReady=false
        end
        Native.update(c)
        -- Register shared listeners regardless of the equipped weapon. Only
        -- unresolved sword-specific thunks wait for native first equipment.
        -- Keep updates, cleanup and resource hooks outside this condition.
        local holdingSword=c.alive and Native.softSword(c)==true
        if not resourceTrace.ready then
            local traceOK,traceWhy=pcall(resourceTrace.install,resourceTrace)
            if not traceOK and traceWhy~=resourceTrace.installError then
                resourceTrace.installError=traceWhy
                Native.log('PURSUIT DEBIT hook install failed: '..tostring(traceWhy))
            end
        end
        if not pursuitCost.ready then
            local costOK,costWhy=pcall(pursuitCost.install,pursuitCost)
            if not costOK and costWhy~=pursuitCost.installError then
                pursuitCost.installError=costWhy
                Native.log('PURSUIT COST install failed: '..tostring(costWhy))
            end
        end
        if not nativeStanceDodge.ready then
            nativeStanceDodge:install()
        end
        if not stance.sharedReady or holdingSword and(not stance.ready or not stance.breakHookReady or not stance.dodgeHooksReady)then
            local installed,why=pcall(function()stance:install(holdingSword)end)
            if not installed and stanceError~=tostring(why) then
                stanceError=tostring(why)
                Native.log('STANCE hook retry: '..stanceError)
            end
        end
        local momentumOK,momentumWhy=pcall(function()
            if not momentum.ready then momentum:install() end
            momentum:syncPassive(c)
        end)
        if not red.sharedReady or holdingSword and(not red.ready or not red.executionReady or not red.ultimateReady)then
            local redOK,redWhy=pcall(function()red:install(window,core,holdingSword)end)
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
        if not pursuitReady then pursuitReady=Native.install()==true end
        if counter.sharedReady and(not holdingSword or counterReady)then return end
        local counterOK,counterResult=pcall(function()return counter:install(holdingSword)end)
        counterReady=counterOK and counterResult==true
        local counterStatus=tostring(counterOK)..'/'..tostring(counterResult)
        if counterStatus~=counterSignature then
            counterSignature=counterStatus
            if not counterOK then Native.log('COUNTER hooks unavailable: '..counterStatus) end
        end
    end)
    if not ok then Native.log('PREFLIGHT failed; gameplay remains gated: '..tostring(err))end
    return false
end)
Native.log(VERSION..' loaded')
