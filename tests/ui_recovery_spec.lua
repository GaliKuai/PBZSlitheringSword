return function(M)
    local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local calls,removed=0,0
    local s=M.new(function()end)
    local widget={remove=function()removed=removed+1 end}
    local c={alive=true,scope='a',now=0}
    local function fail()calls=calls+1;error('viewport unavailable')end
    s:update(c,widget,fail);eq(calls,1);eq(removed,1)
    c.now=.5;s:update(c,widget,fail);eq(calls,1)
    for _,t in ipairs({1,3,7,15,30})do c.now=t;s:update(c,widget,fail)end
    eq(calls,4)
    c.scope='b';s:update(c,widget,function()calls=calls+1 end);eq(calls,5);eq(s.failures,0)
    s:update(nil,widget,fail);eq(removed,5)
    c.now=0;s:update(c,widget,function()calls=calls+1 end);eq(calls,6)
    return {{name='UI异常退避、次数上限、新作用域及恢复',passed=true}},count
end
