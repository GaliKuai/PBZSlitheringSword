return function(E,V)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local sword={path='/PBZCombatAsset/ActorData/Players/Hun/Weapon/SlitheringSword/Weapon_Hun_SlitheringSword.Weapon_Hun_SlitheringSword'}
        local other={path='OtherWeapon'};local slots={[0]=sword,[1]=other,count=2,reads=0}
        local weapons={IsValid=function()return true end,
            GetCurrentWeaponIndex=function()return slots.currentIndex or 0 end,
            GetSlotWeapons=function(_,tag)eq(tag.TagName,'Weapon.Slot.Main');return slots.count end,
            GetSlotWeapon=function(_,tag,index,data)
                eq(tag.TagName,'Weapon.Slot.Main');eq(index==0 or index==1 or index==2,true);slots.reads=slots.reads+1
                data.WeaponConfig={wrapped=slots[index]};return slots[index]~=nil
            end}
        local cls={IsValid=function()return true end}
        local n={valid=function(o)return type(o)=='table'and type(o.IsValid)=='function'and o:IsValid()end,
            find=function(path)eq(path,'/Script/SGameCombatSystem.CharacterWeaponsComponent');return cls end,
            object=function(o)return o.wrapped end,path=function(o)return o and o.path end,
            sameRef=function(ref,obj)return ref~=nil and ref==obj end,ref=function(o)return o end}
        local c={alive=true,current=true,scope='world',pawn={GetComponentByClass=function(_,cl)eq(cl,cls);return weapons end}}
        n.softSword=function()return c.current end
        FName=function(x)return x end
        return n,c,slots,sword,other,weapons
    end
    test('灵蛇在任一装备槽都保留HUD资格，允许切刀蓝条',function()
        local n,c,s,sword,other=setup();eq(E.read(n,c),true);eq(s.reads,2)
        s[0]=other;s[1]=sword;eq(E.read(n,c),true);eq(s.reads,4)
    end)
    test('卸下后下一次直接读取隐藏，重新装备恢复',function()
        local n,c,s,sword,other=setup();eq(E.read(n,c),true)
        s[0]=other;eq(E.read(n,c),false);s[1]=sword;eq(E.read(n,c),true)
    end)
    test('空槽、未初始化及无效槽数默认隐藏且不访问未知索引',function()
        local n,c,s=setup();c.current=false;s.count=0;eq(E.read(n,c),false);eq(s.reads,0)
        s.count=7;eq(E.read(n,c),false);eq(s.reads,0)
        s.count=1;s[0]=nil;eq(E.read(n,c),false);eq(s.reads,1)
    end)
    test('主槽数量异常时，切回已确认持有的灵蛇可恢复 HUD 资格',function()
        local n,c,s=setup();s.count=3;c.current=false
        eq(E.read(n,c),false)
        c.current=true;eq(E.read(n,c),true);eq(s.reads,0)
        c.current=false;eq(E.read(n,c),false)
    end)
    test('未装备时先隐藏，不再获取原生HUD布局',function()
        local n,c,s,sword,other=setup();s[0]=other
        eq(V.read(n,c,E),0)
        c.alive=false;eq(E.read(n,c),false)
    end)
    test('三个主槽时蓝色切手和衰减只核对已记录的灵蛇原槽',function()
        local n,c,s,sword,other,weapons=setup()
        c.current=false;s.count=3;s[0]=other;s[2]=sword
        local state={mode='blue_pending',energy=300,generation=4}
        local binding={scope=c.scope,state=state,generation=4,component=weapons,originIndex=2,originConfig=sword}
        eq(E.read(n,c,state,binding),true);eq(s.reads,1)
        state.mode='blue_active';eq(E.read(n,c,state,binding),true);eq(s.reads,2)
        s[2]=other;eq(E.read(n,c,state,binding),false);eq(s.reads,3)
        s[2]=sword;state.generation=5;eq(E.read(n,c,state,binding),false);eq(s.reads,3)
    end)
    test('普通紫条切刀隐藏且不清势能，蓝色和金色才允许跨武器显示',function()
        local n,c,s=setup();c.current=false
        local state={mode='purple',energy=250};eq(E.read(n,c,state),false);eq(state.energy,250)
        for _,mode in ipairs({'blue_pending','blue_active','gold'})do state.mode=mode;eq(E.read(n,c,state),true)end
        state.mode='red_active';eq(E.read(n,c,state),false)
        state.mode='blue_active';state.energy=0;eq(E.read(n,c,state),false)
        c.current=true;state.mode='purple';eq(E.read(n,c,state),true)
    end)

    test('审核回归：三主槽下离手灵蛇的金色应显示HUD',function()
        local n,c,s,sword,other,weapons=setup()
        c.current=false;s.count=3;s[0]=other;s[2]=sword
        local state={mode='gold',energy=300,generation=4}
        local binding={scope=c.scope,state=state,generation=4,component=weapons,originIndex=2,originConfig=sword}
        state.swordEquipment={scope=c.scope,generation=4,component=weapons,index=2,config=sword}
        eq(E.read(n,c,state,binding),true)
        s[2]=other;eq(E.read(n,c,state),false)
        s[2]=sword;state.generation=5;eq(E.read(n,c,state),false)
    end)
    test('红色转金直接记录当前第三槽，离手后仍可显示并检测卸下',function()
        local n,c,s,sword,other=setup()
        s.count=3;s.currentIndex=2;s[0]=other;s[2]=sword
        local state={mode='gold',energy=300,generation=1}
        E.capture(n,c,state);eq(state.swordEquipment.index,2)
        c.current=false;eq(E.read(n,c,state),true)
        s[2]=other;eq(E.read(n,c,state),false)
    end)
    return rows,count
end
