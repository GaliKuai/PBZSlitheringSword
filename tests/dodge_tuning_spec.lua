return function(Tuning)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local function setup()
        local input={reads=0,logs={}}
        local t=Tuning.new('fixture',function(s)input.logs[#input.logs+1]=s end,function(path)
            eq(path,'fixture');input.reads=input.reads+1
            if input.fail then error('read denied')end
            return input.text
        end)
        return t,input
    end
    test('默认100保留原速度，单文件每秒读取，菜单暂停后更新不依赖游戏时钟',function()
        local t,i=setup();t:update(0)
        eq(t:snapshot().slow,.7);eq(t:snapshot().blendOut,.18/.7)
        i.text='DodgeSpeed=50\r\nReturnSpeed=200\r\n'
        t:update(.5);eq(i.reads,1);eq(t.speed,100)
        t:update(1);eq(i.reads,2);eq(t.speed,50);eq(t.returnSpeed,200)
        eq(t:snapshot().slow,.35);eq(t:snapshot().blendOut,.18/.7/2)
        local snapshot=t:snapshot();snapshot.slow=10;eq(t:snapshot().slow,.35)
        i.text=nil;t:update(2);eq(t.speed,100);eq(t.returnSpeed,100)
    end)
    test('BOM注释及未知键兼容，两个速度独立且有界，快慢均可配置',function()
        local t,i=setup();i.text='\239\187\191# motion\nDodgeSpeed=200 ; fast\nReturnSpeed=50\nFutureKey=on\n'
        t:update(0);eq(t.speed,200);eq(t.returnSpeed,50);eq(t:snapshot().slow,1.4);eq(t:snapshot().blendOut,.18/.7*2)
        i.text='ReturnSpeed=125';t:update(1);eq(t.speed,100);eq(t.returnSpeed,125)
        eq(#i.logs,0)
    end)
    test('无效截断重复越界超大或读失败整份保留最后有效值，重复错误限日志',function()
        local t,i=setup();i.text='DodgeSpeed=80\nReturnSpeed=120';t:update(0)
        local time=0
        for _,bad in ipairs({'DodgeSpeed=0','DodgeSpeed=201','ReturnSpeed=49','DodgeSpeed=nan','DodgeSpeed=inf',
            'ReturnSpeed=99.5','DodgeSpeed=50\nDodgeSpeed=60','DodgeSpeed=50\nReturnSpeed=',
            'bad line',string.rep('x',1025)})do
            i.text=bad;time=time+1;t:update(time);eq(t.speed,80);eq(t.returnSpeed,120)
            local before=#i.logs;time=time+1;t:update(time);eq(#i.logs,before)
        end
        i.fail=true;time=time+1;t:update(time);eq(t.speed,80);eq(t.returnSpeed,120)
        i.fail=false;i.text='DodgeSpeed=60\nReturnSpeed=100';time=time+1;t:update(time)
        eq(t.speed,60);eq(t.returnSpeed,100);eq(t.lastError,nil)
    end)
    return rows,count
end
