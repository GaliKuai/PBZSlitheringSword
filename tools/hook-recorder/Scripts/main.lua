local dir=assert(debug.getinfo(1,'S').source:match('^@(.*[/\\])'))
local Log=dofile(dir..'log_window.lua')
local Hotkeys=dofile(dir..'hotkeys.lua')
local Batch=dofile(dir..'probe_candidates.lua')
local QTE=dofile(dir..'qte_probe.lua')
local Feedback=dofile(dir..'feedback.lua')
local output=assert(os.getenv('LOCALAPPDATA'))..'/PBZHookRecorder/'
local sources={
    {name='ue4ss',path=dir..'../../../UE4SS.log'},
    {name='game',path=os.getenv('LOCALAPPDATA')..'/ProjectPBZ/Saved/Logs/ProjectPBZ.log'},
}
local candidates={'PendingSetCurrentWeapon','SetCurrentWeapon','ForceSetNextWeapon','SetSlotWeapon'}
local returnsBool={PendingSetCurrentWeapon=true,SetCurrentWeapon=true}
local prefix='/Script/SGameCombatSystem.CharacterWeaponsComponent:'
local loadCandidates={
    {name='GameInstance.LoadGame',path='/Script/ProjectPBZ.PBZGameInstance:LoadGame'},
    {name='SaveLoadSubsystem.LoadGame',path='/Script/ProjectPBZ.PBZSaveLoadSubsystem:LoadGame'},
    {name='SaveLoadSubsystem.LoadGameOnStart',path='/Script/ProjectPBZ.PBZSaveLoadSubsystem:LoadGameOnStart'},
    {name='BP_GameInstance.EndPBZLoadingScreen',path='/Game/PBZContent/Blueprint/BP_GameInstance.BP_GameInstance_C:EndPBZLoadingScreen',script=true},
    {name='PlayerController.ClientRestart',path='/Script/Engine.PlayerController:ClientRestart',localPlayer=true},
}
local qteBindings={} -- process-lifetime; stop only disconnects the active recording
local session,finishing,unhookFailed
local serial=0
local limit=256
local function announce(text) print('[PBZHookRecorder] '..text..'\n') end
local configPath=output..'hotkeys.ini'
local userConfig=io.open(configPath,'rb')
if userConfig then userConfig:close() else configPath=dir..'../hotkeys.ini' end
local loaded,hotkeys=pcall(Hotkeys.load,configPath,Key,ModifierKey)
if not loaded then announce('HOTKEY CONFIG ERROR: '..tostring(hotkeys));return end
local profileConfig=io.open(output..'probe.ini','rb') or io.open(dir..'../probe.ini','rb')
local mode='batch'
if profileConfig then
    local text=profileConfig:read(65) or ''
    profileConfig:close()
    mode=#text<=64 and text:match('^%s*Mode%s*=%s*(%a+)%s*$')
end
if mode~='batch' and mode~='load' and mode~='weapons' and mode~='qte' then
    announce('PROBE CONFIG ERROR: expected Mode=batch, Mode=load, Mode=weapons or Mode=qte');return
end
local duration=mode=='weapons' and 45 or mode=='qte' and 90 or 120
if mode=='qte' then limit=1024 end
local feedback=Feedback.new(dir,output)
local function valid(o) return o and o:IsValid() end
local function uncaught(action)
    local ok,err=pcall(action)
    if not ok then announce('error: '..tostring(err)) end
end
local function capture(s,row,phase,receiver,slotArg,indexArg,configArg,resultArg)
    if session~=s then return end
    row[phase]=row[phase]+1
    if #s.events>=limit then s.skipped=s.skipped+1;return end
    local ok,localEvent=pcall(function()
        local component=receiver:get()
        if not valid(component) then return end
        local owner=component:GetOwner()
        if not valid(owner) then return end
        local controller=owner.Controller
        if not valid(controller) or not controller:IsLocalPlayerController() then return end
        local slot=slotArg:get()
        if not slot or slot.TagName:ToString()~='Weapon.Slot.Main' then return end
        row.localHits=row.localHits+1
        local config=configArg and row.name=='SetSlotWeapon' and configArg:get()
        local configName=valid(config) and config:GetFullName() or ''
        local nativeResult
        if resultArg then nativeResult=resultArg:get() end
        local requested,current=indexArg:get(),component:GetCurrentWeaponIndex(slot,false)
        if mode=='batch' then
            s.events[#s.events+1]=Log.line(#s.events+1,os.time(),phase,row.name,nil,nil,nil,nil,
                'Weapon.Slot.Main',requested,current,configName,nativeResult)
        else
            s.events[#s.events+1]=Log.line(#s.events+1,os.time(),phase,row.name,
                'Weapon.Slot.Main',requested,current,configName,nativeResult)
        end
    end)
    if not ok then
        row.readErrors=row.readErrors+1
        if not row.firstError then row.firstError=tostring(localEvent) end
    end
end

local function captureLifecycle(s,row,phase,context,...)
    if session~=s then return end
    row[phase]=row[phase]+1
    if #s.events>=limit then s.skipped=s.skipped+1;return end
    local scope=row.scope
    local arg1=...
    local arg4=select(4,...)
    local ok,err=pcall(function()
        local world,pawn,object,value,controller
        if scope=='map' then
            local receiver=context and context:get()
            world=valid(receiver) and receiver:GetFullName() or nil
        elseif scope=='controller' then
            controller=context and context:get()
            if not valid(controller) or not controller:IsLocalPlayerController() then return end
            pawn=controller.Pawn
        elseif scope=='component' then
            local receiver=context and context:get()
            pawn=valid(receiver) and receiver:GetOwner()
            controller=valid(pawn) and pawn.Controller
            if not valid(controller) or not controller:IsLocalPlayerController() then return end
        elseif scope=='widget' then
            local receiver=context and context:get()
            if valid(receiver) then
                controller=receiver:GetOwningPlayer()
                if valid(controller) then
                    if not controller:IsLocalPlayerController() then return end
                    pawn=controller.Pawn
                end
                object=receiver:GetFullName()
            end
        elseif scope=='ability' then
            local receiver=context and context:get()
            if not valid(receiver) then return end
            pawn=receiver:GetAvatarActorFromActorInfo()
            controller=valid(pawn) and pawn.Controller
            if not valid(controller) or not controller:IsLocalPlayerController() then return end
            if row.captureCancelled and arg1 then value=arg1:get() end
        elseif scope=='teleport' then
            if arg1 then world=arg1:get() end
        elseif scope=='teleport_result' then
            if arg4 then value=arg4:get() end
        end
        row.localHits=row.localHits+1
        local pawnName=valid(pawn) and pawn:GetFullName() or nil
        if mode=='batch' then
            s.events[#s.events+1]=Log.line(#s.events+1,os.time(),phase,row.name,
                world,pawnName,object,value,nil,nil,nil,nil,nil)
        else
            s.events[#s.events+1]=Log.line(#s.events+1,os.time(),phase,row.name,world,pawnName)
        end
    end)
    if not ok then
        row.readErrors=row.readErrors+1
        if not row.firstError then row.firstError=tostring(err) end
    end
end

local mapHooks
local function setupMapHooks()
    local hooks={
        {name='Engine.LoadMap',phase='pre',register=RegisterLoadMapPreHook},
        {name='Engine.LoadMap',phase='post',register=RegisterLoadMapPostHook},
    }
    for _,hook in ipairs(hooks) do
        local ok,err=pcall(hook.register,function(_,world)
            local s=session
            if s then captureLifecycle(s,s.mapRows[hook.phase],hook.phase,world) end
        end)
        hook.status=ok and 'registered' or 'unavailable'
        if not ok then hook.error=tostring(err) end
    end
    return hooks
end

local function export(s)
    local header={'key\tvalue\n',Log.line('state',s.complete and 'closed' or 'partial'),
        Log.line('mode',mode),Log.line('recording_id',s.id),Log.line('end_reason',s.reason),Log.line('start_unix_utc_seconds',s.start),
        Log.line('end_unix_utc_seconds',s.stop),Log.line('event_limit',limit),
        Log.line('events_saved',#s.events),Log.line('callbacks_skipped_after_limit',s.skipped),
        Log.line('start_hotkey',hotkeys.start.label),Log.line('stop_hotkey',hotkeys.stop.label)}
    for _,source in ipairs(sources) do
        local target=s.path..'/'..source.name..'.log'
        local ok,status,bytes=pcall(Log.copyWindow,source.path,s.first[source.name],s.last[source.name],target)
        if not ok then bytes=0 end
        if bytes==0 then Log.write(target,'') end
        header[#header+1]=Log.line(source.name..'_log',ok and status or 'export_error: '..tostring(status))
        header[#header+1]=Log.line(source.name..'_bytes',bytes)
    end
    local eventColumns='slot\trequested_index\tcurrent_index\tconfig\tnative_return'
    if mode=='load' then eventColumns='world\tpawn'
    elseif mode=='batch' or mode=='qte' then eventColumns='world\tpawn\tobject\tvalue\t'..eventColumns end
    Log.write(s.path..'/events.tsv','seq\tunix_utc_seconds\tphase\thook\t'..eventColumns..'\n'..table.concat(s.events))
    local hitColumn=mode=='weapons' and 'local_main_slot_hits' or 'events_matched'
    header[#header+1]='\nhook\tregistration\tpre_hits_all\tpost_hits_all\t'..hitColumn..'\tread_errors\tfirst_error\tunhook\n'
    for _,row in ipairs(s.hooks) do
        header[#header+1]=Log.line(row.name,row.status,row.pre,row.post,row.localHits,row.readErrors,row.firstError,row.unhook)
    end
    if mode=='qte' then for _,row in ipairs(s.hooks)do header[#header+1]=Log.line('suppressed.'..row.name,row.suppressed or 0)..Log.line('flags.'..row.name,row.flags or 'unavailable')end end
    Log.write(s.path..'/summary.tsv',table.concat(header))
end

local function stop(reason)
    local s=session
    if not s then return end
    session=nil;finishing=true
    s.stop=os.time();s.reason=reason;s.complete=true
    for _,row in ipairs(s.hooks) do
        if row.binding then
            row.binding.active=nil;row.unhook='retained_inert'
        elseif row.preId then
            local ok,err=pcall(UnregisterHook,row.path,row.preId,row.postId)
            row.unhook=ok and 'requested' or tostring(err)
            if not ok then s.complete=false;unhookFailed=true end
        end
    end
    announce('END id='..s.id..' reason='..reason..' events='..#s.events)
    for _,source in ipairs(sources) do s.last[source.name]=Log.position(source.path) end
    ExecuteAsync(function()
        local ok,err=pcall(function()
            for attempt=1,5 do
                s.path=feedback.stage(s.id)
                if s.path then break end
                if attempt==5 then error('cannot create a unique recording folder') end
                serial=serial+1
                s.id=s.stamp..'-'..string.format('%03d',serial)
            end
            export(s)
        end)
        if ok then
            local launched,message=feedback.launch('--finish',s.id)
            if launched then
                announce('NAMING id='..s.id)
            else
                local published,fallbackError=feedback.publishByTime(s.path,s.id)
                if published then announce('SAVED '..output..s.id..' (naming helper unavailable: '..tostring(message)..')')
                else announce('PENDING id='..s.id..': '..tostring(message)..'; '..tostring(fallbackError)) end
            end
        else
            feedback.launch('--stop')
            announce('EXPORT FAILED id='..s.id..': '..tostring(err))
        end
        finishing=false
    end)
end

local function start()
    serial=serial+1
    local stamp=os.date('!%Y%m%d-%H%M%SZ')
    local id=stamp..'-'..string.format('%03d',serial)
    local s={id=id,stamp=stamp,start=os.time(),events={},skipped=0,hooks={},first={},last={}}
    for _,source in ipairs(sources) do s.first[source.name]=Log.position(source.path) end
    local registered=0
    local function register(row,preHook,postHook)
        s.hooks[#s.hooks+1]=row
        local ok,pre,post=pcall(RegisterHook,row.path,preHook,postHook)
        if ok and type(pre)=='number' and type(post)=='number' then
            row.preId=pre;row.postId=post;row.status='registered';registered=registered+1
        else row.status='unavailable';row.firstError=tostring(pre) end
    end
    if mode=='qte' then
        for _,candidate in ipairs(QTE.candidates)do
            local row={};for k,v in pairs(candidate)do row[k]=v end
            row.pre=0;row.post=0;row.localHits=0;row.readErrors=0
            local binding=qteBindings[row.path]
            if not binding then
                local fn=StaticFindObject(row.path)
                local ok,flags=pcall(function()return fn:GetFunctionFlags()end)
                if ok and type(flags)=='number'then
                    binding={flags=flags,script=(flags&0x400)==0}
                    local function captureQTE(phase,...)
                        local active=binding.active
                        if not active or session~=active.session then return end
                        local current=active.row;local recording=active.session
                        current[phase]=current[phase]+1
                        if #recording.events>=limit then recording.skipped=recording.skipped+1;return end
                        local good,event=pcall(QTE.capture,current,phase,...)
                        if not good then current.readErrors=current.readErrors+1;current.firstError=current.firstError or tostring(event)
                        elseif event then
                            current.localHits=current.localHits+1
                            recording.events[#recording.events+1]=Log.line(#recording.events+1,os.time(),phase,current.name,nil,event.pawn,event.object,event.value,nil,nil,nil,nil,nil)
                        end
                    end
                    binding.pre=function(...)captureQTE('pre',...)end
                    binding.post=function(...)captureQTE('post',...)end
                    local good,pre,post
                    if binding.script then good,pre,post=pcall(RegisterHook,row.path,binding.post)
                    else good,pre,post=pcall(RegisterHook,row.path,binding.pre,binding.post)end
                    if good and type(pre)=='number'and type(post)=='number'then
                        binding.preId=pre;binding.postId=post;qteBindings[row.path]=binding
                    else row.firstError=tostring(pre);binding=nil end
                else row.firstError='exact UFunction flags unavailable; registration skipped';binding=nil end
            end
            s.hooks[#s.hooks+1]=row
            if binding then
                row.binding=binding;row.script=binding.script;row.flags=binding.flags;row.status='registered'
                row.preId=binding.preId;row.postId=binding.postId
                binding.active={row=row,session=s};registered=registered+1
            else row.status='unavailable'end
        end
    elseif mode~='weapons' then
        s.mapRows={}
        for _,hook in ipairs(mapHooks) do
            local row={name=hook.name..'.'..hook.phase,scope='map',pre=0,post=0,localHits=0,readErrors=0,
                status=hook.status,firstError=hook.error,unhook='gated'}
            s.mapRows[hook.phase]=row
            s.hooks[#s.hooks+1]=row
            if hook.status=='registered' then registered=registered+1 end
        end
        local function registerLifecycle(hook)
            local scope=hook.localPlayer and 'controller' or hook.scope
            local row={name=hook.name,path=hook.path,scope=scope,captureCancelled=hook.captureCancelled,
                pre=0,post=0,localHits=0,readErrors=0}
            local function postHook(...) captureLifecycle(s,row,'post',...) end
            if hook.script then
                -- UE4SS 1ceefac8 uses the first callback for the script post hook.
                register(row,postHook)
            else
                register(row,function(...) captureLifecycle(s,row,'pre',...) end,postHook)
            end
        end
        for _,hook in ipairs(loadCandidates) do registerLifecycle(hook) end
        if mode=='batch' then
            for _,hook in ipairs(Batch) do registerLifecycle(hook) end
        end
    end
    if mode~='load' and mode~='qte' then
        for _,name in ipairs(candidates) do
            local row={name=name,path=prefix..name,pre=0,post=0,localHits=0,readErrors=0}
            local function preHook(...) capture(s,row,'pre',...) end
            local function postHook(receiver,...)
                if returnsBool[name] then
                    -- UE4SS 1ceefac8 passes a non-void return before the original inputs.
                    local result,slot,index=...
                    capture(s,row,'post',receiver,slot,index,nil,result)
                else
                    capture(s,row,'post',receiver,...)
                end
            end
            register(row,preHook,postHook)
        end
    end
    session=s
    announce('BEGIN id='..id..' mode='..mode..' registered='..registered..'/'..#s.hooks..' max_seconds='..duration)
    ExecuteAsync(function()
        local ok,message=feedback.launch('--start')
        if not ok then announce('START CUE UNAVAILABLE: '..tostring(message)) end
    end)
    ExecuteWithDelay(duration*1000,function()
        ExecuteInGameThread(function() if session==s then uncaught(function()stop('timeout')end) end end)
    end)
end

local function bind(binding,action)
    local function queue()
        ExecuteInGameThread(function() uncaught(action) end)
    end
    if #binding.modifiers==0 then RegisterKeyBind(binding.key,queue)
    else RegisterKeyBind(binding.key,binding.modifiers,queue) end
end
local function startIfIdle()
    if session or finishing then return end
    if unhookFailed then announce('restart required after unhook failure');return end
    start()
end
if mode~='weapons' and mode~='qte' then mapHooks=setupMapHooks() end
if hotkeys.start.id==hotkeys.stop.id then
    bind(hotkeys.start,function()if session then stop('hotkey')else startIfIdle()end end)
else
    bind(hotkeys.start,startIfIdle)
    bind(hotkeys.stop,function()stop('hotkey')end)
end
announce('READY start='..hotkeys.start.label..' stop='..hotkeys.stop.label..'; mode='..mode..'; idle with capture inactive; version=1.3.1-qte')
