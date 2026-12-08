return function(Config,Core,cfg)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function near(a,b)count=count+1;assert(math.abs(a-b)<1e-8,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local function load(text,base)
        local c={};for k,v in pairs(base or cfg)do c[k]=v end
        local logs={}
        Config.loadMenu(c,'fixture',function()return text end,function(s)logs[#logs+1]=s end)
        return c,logs
    end
    test('菜单24项默认值完整往返，不开放闪身和底层结构',function()
        local n,text=0,{}
        for key,m in pairs(Config.menu)do
            n=n+1;local r=Config.schema[key]
            local value=r[2]=='boolean'and(r[1]and'On'or'Off')or tostring(r[1]*m.scale+(m.offset or 0))
            text[#text+1]=key..'='..value
        end
        eq(n,24);eq(Config.menu.goldRecedeSeconds,nil);eq(Config.menu.hudWidth,nil)
        local got=load(table.concat(text,'\r\n'))
        for key in pairs(Config.menu)do
            if type(cfg[key])=='number'then near(got[key],cfg[key])else eq(got[key],cfg[key])end
        end
    end)
    test('点数百分比与米正确映射到实际底层配置，保留未公开字段',function()
        local got=load('\239\187\191; Settings\r\nexecutionRestorePercent=90\ncounterTakenMultiplier=75\nredShachiCostMultiplier=40\nblueHealthMultiplier=125\nblueShachiMultiplier=0\npursuitRange=12.5\npassiveAttackSpeedBonus=35\nstanceToggleEnabled=Off\nultimateChoiceSeconds=2.5\n')
        near(got.executionRestorePercent,30);near(got.counterTakenMultiplier,.25)
        near(got.redShachiCostMultiplier,.6);near(got.blueHealthMultiplier,2.25);near(got.blueShachiMultiplier,1)
        near(got.pursuitRange,1250);near(got.passiveAttackSpeedBonus,.35)
        eq(got.stanceToggleEnabled,false);near(got.ultimateChoiceSeconds,2.5);eq(got.goldRecedeSeconds,cfg.goldRecedeSeconds)
        local s=Core.new(got);s.energy=101;near(s:attackSpeed(1.5),2.025)
        s.energy=100;near(s:attackSpeed(1.5),1.5)
        s.energy=0;s:execution('menu',true);near(s.energy,90)
    end)
    test('无菜单文件保持已有JSON，非法字段不覆盖其他有效配置',function()
        local base={goldMultiplier=7,gainPerfectGuard=37,stanceToggleEnabled=false}
        local got=load(nil,base);eq(got.goldMultiplier,7);eq(got.gainPerfectGuard,37);eq(got.stanceToggleEnabled,false)
        local logs;got,logs=load('goldMultiplier=NaN\ngainPerfectGuard=51\nstanceToggleEnabled=maybe\npursuitRange=999\n',base)
        eq(got.goldMultiplier,7);eq(got.gainPerfectGuard,51);eq(got.stanceToggleEnabled,false);eq(#logs>=3,true)
    end)
    test('重复键和超大文件整体拒绝，大小写注释和合法开关均匹配菜单',function()
        local got=load('gainPerfectGuard=10\nGAINPERFECTGUARD=20');eq(got.gainPerfectGuard,cfg.gainPerfectGuard)
        got=load(string.rep(' ',65537));eq(got.gainPerfectGuard,cfg.gainPerfectGuard)
        got=load('# comment\nGAINPERFECTGUARD = 30 ; reward\nstanceToggleEnabled=false\n')
        eq(got.gainPerfectGuard,30);eq(got.stanceToggleEnabled,false)
        for _,v in ipairs({'On','true','1','yes'})do eq(load('stanceToggleEnabled='..v).stanceToggleEnabled,true)end
        for _,v in ipairs({'Off','false','0','no'})do eq(load('stanceToggleEnabled='..v).stanceToggleEnabled,false)end
    end)
    test('公开数值范围两端可达，越界及表达式不能进入运行配置',function()
        for key,m in pairs(Config.menu)do
            local r=Config.schema[key]
            if r[2]~='boolean'then
                for _,v in ipairs({r[2],r[3]})do near(load(key..'='..tostring(v*m.scale+(m.offset or 0)))[key],v)end
                for _,v in ipairs({'1e999','-1e999','0/0','os.execute(1)','0x10','1 trailing'})do
                    eq(load(key..'='..v)[key],cfg[key])
                end
            end
        end
    end)
    return rows,count
end
