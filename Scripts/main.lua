-- 0.1.3-weakref. Single-key native pursuit validation; auto counter gated.
local dir=assert(debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])'))
local cfg=dofile(dir..'config.lua').load(dir..'../config.json')
local Native=dofile(dir..'pursuit_native.lua').new(cfg)
local Core=dofile(dir..'core.lua');local core=Core.new(cfg)
local validation=dofile(dir..'pursuit_validation.lua').new(Native,Core,dofile(dir..'bridge.lua'),cfg)
RegisterKeyBind(Key.F9,function()
    ExecuteInGameThread(function()
        local ok,err=pcall(function()validation:request(Native.context())end)
        if not ok then Native.log('VALIDATION failed: '..tostring(err))end
    end)
end)
local scope,signature,attempts=nil,nil,0
Native.install() -- bind native equipment writes before the first player loads
LoopInGameThreadWithDelay(1000,function()
    local ok,err=pcall(function()
        local c=Native.context()
        if not c then Native.update(nil);return end
        if scope~=c.scope then
            Native.restore(c);core:reset('scope changed',c.scope);core.now=c.now
            scope=c.scope;signature=nil;attempts=0
        end
        Native.update(c)
        if attempts>=30 then return end
        attempts=attempts+1
        local hooks=Native.install()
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
Native.log('0.1.3-weakref loaded; F9 validates one locked-target pursuit with synthetic energy; execution actors resolve FWeakObjectPtr; automatic counter gameplay disabled')
