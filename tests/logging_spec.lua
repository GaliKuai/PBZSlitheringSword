return function(M)
    local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local output={};local log=M.new(function(s)output[#output+1]=s end)
    for _,s in ipairs({'STANCE INPUT guard_pressed','MANUAL SIDESTEP native ordinary side=left activation=1','GOLD damage confirmed segment=1',
        'RED native five-hit activated','MOMENTUM award=guard',
        'PURSUIT completed pair recorded serial=1 handle=206',
        'PURSUIT stale pair matched confirmed completion handle=206',
        'PURSUIT native start serial=1 activation=2',
        'PURSUIT native end serial=1 cancelled=true',
        'PURSUIT pair snapshot serial=1 handle=197 stage=dispatch_return',
        'QTE rejected native Shadow Arm eligibility for the local pursuit'})do log(s)end
    eq(#output,0)
    log('PURSUIT TRACE id=1 stage=sample dt=0.1');eq(#output,0)
    log('LT BLUE TRACE activation=1 switch returned current=1 cooldown=0.5 mode=blue_pending energy=300');eq(#output,1)
    for _,s in ipairs({'0.2.63 loaded','RED activation rejected ability lookup: native exception',
        'GOLD native attack calculation readback differs','PROTECTION cleanup failed',
        'BLUE hook failed native exception','Startup hooks deferred: not ready',
        'PURSUIT pair failure serial=42 reason=invalid_execution_handle',
        'QTE closed without fee: native input component unavailable'})do
        local before=#output;log(s);eq(#output,before+1)
    end
    local before=#output
    for i=1,30 do log('PURSUIT RESOURCE dispatch serial='..i..' weapon=ThunderSpear before=5 after=5')end
    eq(#output,before+24)
    log('completion audit failed: native SpiritShadow decreased; no energy fee settled')
    eq(#output,before+25)
    log('PURSUIT DEBIT modify_post before=6 after=5 op=0 value=-1')
    eq(#output,before+26)
    return {{name='生产日志隐藏逐事件调试且保留启动和真实错误',passed=true}},count
end
