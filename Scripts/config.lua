-- Startup-only, bounded JSON configuration. No game hooks, writes or polling.
-- Numeric entries are {default,min,max}; switch entries are {default,'boolean'}.
local M={}
M.schema={
    gainPerfectGuard={25,0,300}, -- 精准防御增加势能|势能获取|每格100，总容量300；数值暂定。
    gainPerfectDodge={25,0,300}, -- 精准闪避增加势能|势能获取|同一次红光完闪只结算一次。
    gainPerfectBlue={50,0,300}, -- 完美蓝光增加势能|势能获取|与普通精准防御互斥结算。
    gainPerfectRed={50,0,300}, -- 完美红光增加势能|势能获取|与普通精准闪避互斥结算。
    passiveAttackSpeedBonus={0.2,0,2}, -- 超过一格的被动攻速加成|被动攻速|0.2表示增加20%，与红色攻速乘算；严格超过100势能。
    ultimateChoiceSeconds={1,0.05,10}, -- LT结束后转色选择时间|LT绝技|秒；绝技活动期间始终保持选择，不使用三格防反窗口。
    stanceToggleEnabled={true,'boolean'}, -- B常驻架势开关|操作偏好|关闭仅禁用B常驻，保留原版长按防御及架势内手动闪身。
    counterTakenMultiplier={0.5,0,1}, -- 防反承伤倍率|完美防反|从完美格挡成功到反击结束；0.5表示减伤50%。
    noEdgeCounterMultiplier={2,1,20}, -- 无兼容武装反击倍率|完美防反|没有带原生追击的影之武装时，反击完成消费一格。
    choiceSeconds={1,0.05,10}, -- 三段选择窗口|时间窗口|秒；追击、剑舞、切刀三选一。
    pursuitSeconds={1,0.05,10}, -- 二段追击窗口|时间窗口|秒；有效输入扣一格，原生起手前失败时返还。
    pendingSeconds={2,0.05,10}, -- 红色待启动窗口|时间窗口|秒。红色不开放充金，这段倒计时从剑舞收招开始。
    bluePendingSeconds={2,0.05,10}, -- 蓝色待启动窗口|时间窗口|秒。切手技结束后计时，充金暂停剩余时间。
    goldChargeSeconds={0.6,0.05,10}, -- 充满金色时间|金色|秒。按住游戏当前绑定的防御键，充满后松开生效。
    goldRecedeSeconds={0.2,0.01,5}, -- 未充满金色退去时间|金色|秒；不会重置红蓝剩余时间。
    goldActiveSeconds={10,0.1,120}, -- 金色生效最长时间|金色|秒。从充满后松开防御键起计。
    goldMultiplier={3,1,20}, -- 金色有效伤害倍率|金色|3 表示原来的 300%。确认命中扣一格，随后 0.3 秒内的命中享受倍率且免扣费。
    redSpeedMultiplier={1.5,1,3}, -- 红色软剑攻速倍率|红色|五连剑舞和红色衰减期间的软剑攻击倍率。
    redShachiCostMultiplier={0,0,1}, -- 红色软剑杀气费用倍率|红色|0表示费用归零，1表示原费用。
    redDrainSeconds={12,0.1,120}, -- 红色满条衰减时间|红色|秒；匀速衰减，处决可补充。
    executionRestorePercent={16.666666666666668,0,100}, -- 处决恢复百分比|势能获取|紫色与红色共用；按总容量300计算，默认恢复50点。
    blueHealthMultiplier={1.5,1,20}, -- 蓝色血量伤害倍率|蓝色|只绑定本次切入的另一把武器。
    blueShachiMultiplier={1.5,1,20}, -- 蓝色敌方杀气削减倍率|蓝色|切手技享受加成，但不启动衰减。
    blueDrainSeconds={12,0.1,120}, -- 蓝色满条衰减时间|蓝色|秒；再次切刀立即取消。
    pursuitRange={800,50,3000}, -- 追击最远距离|完美防反|游戏厘米；死亡、无敌、超距取消且不扣费。
    hudWidth={245,100,1200}, -- 势能条宽度|界面|三段总宽，参考像素。
    hudHeight={9.6,3,80}, -- 势能条高度|界面|参考像素。
}
-- Menu values are in player-facing units: display = runtime * scale + offset.
-- Defaults and bounds always come from schema; tools/build_menu.py generates JS.
M.menu={
    gainPerfectGuard={label='精准防御奖励（点）',group='势能获取',scale=1,step=5},
    gainPerfectDodge={label='精准闪避奖励（点）',group='势能获取',scale=1,step=5},
    gainPerfectBlue={label='完美蓝光奖励（点）',group='势能获取',scale=1,step=5},
    gainPerfectRed={label='完美红光奖励（点）',group='势能获取',scale=1,step=5},
    executionRestorePercent={label='处决恢复势能（点）',group='势能获取',scale=3,step=5,help='紫色与红色共用，默认50点，上限300点。'},
    passiveAttackSpeedBonus={label='超过一格攻速加成（%）',group='被动攻速',scale=100,step=5,help='势能严格超过100时生效；与红色倍率乘算，默认20%与1.5倍合为1.8倍。'},
    counterTakenMultiplier={label='反击期间减伤（%）',group='完美防反',scale=-100,offset=100,step=5},
    noEdgeCounterMultiplier={label='无兼容武装反击伤害（倍）',group='完美防反',scale=1,step=.1},
    pursuitSeconds={label='二格追击输入时间（秒）',group='选择窗口',scale=1,step=.05},
    choiceSeconds={label='三格红／蓝／追击选择（秒）',group='选择窗口',scale=1,step=.05},
    redSpeedMultiplier={label='剑舞及红色攻击基础攻速（倍）',group='红色',scale=1,step=.1,help='与被动攻速乘算。'},
    redShachiCostMultiplier={label='软剑重击杀气费用减免（%）',group='红色',scale=-100,offset=100,step=5},
    redDrainSeconds={label='满条衰减时间（秒）',group='红色',scale=1,step=.5},
    pendingSeconds={label='收招后接招时间（秒）',group='红色',scale=1,step=.05},
    blueHealthMultiplier={label='生命伤害加成（%）',group='蓝色',scale=100,offset=-100,step=5},
    blueShachiMultiplier={label='敌方杀气伤害加成（%）',group='蓝色',scale=100,offset=-100,step=5},
    blueDrainSeconds={label='满条衰减时间（秒）',group='蓝色',scale=1,step=.5},
    bluePendingSeconds={label='切手技后接招时间（秒）',group='蓝色',scale=1,step=.05},
    goldChargeSeconds={label='蓄满时间（秒）',group='金色',scale=1,step=.05},
    goldActiveSeconds={label='最大持续时间（秒）',group='金色',scale=1,step=.5},
    goldMultiplier={label='伤害倍率（倍）',group='金色',scale=1,step=.1},
    ultimateChoiceSeconds={label='绝技结束后转色选择（秒）',group='LT绝技',scale=1,step=.05,help='绝技活动期间仍保持；从实际结束时刻开始计时。'},
    pursuitRange={label='最大追击距离（米）',group='追击',scale=.01,step=.5},
    stanceToggleEnabled={label='B常驻架势',group='操作偏好',scale=1,help='关闭后B恢复原用途；长按防御和架势内手动闪身保留。'},
}
local MAX_BYTES=65536
-- Parse JSON as data only. Objects, arrays and wrong-typed values are parsed so
-- one bad setting can fall back without discarding other valid settings.
local function decode(text)
    local i,n=1,#text
    local function fail()error('invalid JSON near byte '..i,0)end
    local function ws()while i<=n and text:sub(i,i):match('[ \t\r\n]')do i=i+1 end end
    local function stringValue()
        if text:sub(i,i)~='"'then fail()end;i=i+1
        local out={}
        while i<=n do
            local c=text:sub(i,i);i=i+1
            if c=='"'then return table.concat(out)end
            if c=='\\'then
                local e=text:sub(i,i);i=i+1
                local escapes={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
                if escapes[e]then c=escapes[e]
                elseif e=='u'then
                    local function hex()
                        local h=text:sub(i,i+3);if #h~=4 or not h:match('^%x%x%x%x$')then fail()end
                        i=i+4;return tonumber(h,16)
                    end
                    local code=hex()
                    if code>=0xD800 and code<=0xDBFF then
                        if text:sub(i,i+1)~='\\u'then fail()end;i=i+2
                        local low=hex();if low<0xDC00 or low>0xDFFF then fail()end
                        code=0x10000+(code-0xD800)*0x400+low-0xDC00
                    elseif code>=0xDC00 and code<=0xDFFF then fail()end
                    c=utf8.char(code)
                else fail()end
            elseif c:byte()<32 then fail()end
            out[#out+1]=c
        end
        fail()
    end
    local value
    value=function(depth)
        if depth>16 then fail()end;ws();local c=text:sub(i,i)
        if c=='{'or c=='['then
            local object=c=='{';local close=object and'}'or']';i=i+1;ws()
            local result,seen={},{}
            if text:sub(i,i)==close then i=i+1;return result,object and'object'or'array'end
            while true do
                local key=#result+1
                if object then ws();key=stringValue();ws();if seen[key]or text:sub(i,i)~=':'then fail()end;seen[key]=true;i=i+1 end
                local v,kind=value(depth+1)
                -- Preserve null as a non-number sentinel for field validation.
                result[key]=kind=='null'and{}or v
                ws();local separator=text:sub(i,i);i=i+1
                if separator==close then break end
                if separator~=','then fail()end
            end
            return result,object and'object'or'array'
        end
        if c=='"'then return stringValue(),'string'end
        for literal,v in pairs({['true']=true,['false']=false,['null']='null'})do
            if text:sub(i,i+#literal-1)==literal then i=i+#literal;return v,literal=='null'and'null'or'boolean'end
        end
        local start=i
        if c=='-'then i=i+1 end
        if text:sub(i,i)=='0'then i=i+1
        elseif text:sub(i,i):match('[1-9]')then repeat i=i+1 until not text:sub(i,i):match('%d')
        else fail()end
        if text:sub(i,i)=='.'then
            i=i+1;if not text:sub(i,i):match('%d')then fail()end
            repeat i=i+1 until not text:sub(i,i):match('%d')
        end
        if text:sub(i,i):match('[eE]')then
            i=i+1;if text:sub(i,i):match('[+-]')then i=i+1 end
            if not text:sub(i,i):match('%d')then fail()end
            repeat i=i+1 until not text:sub(i,i):match('%d')
        end
        local number=tonumber(text:sub(start,i-1));if not number then fail()end
        return number,'number'
    end
    if text:sub(1,3)=='\239\187\191'then i=4 end
    local root,kind=value(0);ws();if i<=n then fail()end
    if kind~='object'then error('config root must be a JSON object',0)end
    return root
end
local function read(path)
    local f=io.open(path,'rb');if not f then return end
    local ok,data=pcall(function()return f:read(MAX_BYTES+1)end);f:close()
    if not ok then error('config file read failed',0)end
    return data
end
function M.load(path,reader,log)
    log=log or function(message)print('[PBZSlitheringSword] CONFIG '..message..'\n')end
    local settings={};for key,r in pairs(M.schema)do settings[key]=r[1]end
    local ok,data=pcall(reader or read,path)
    if not ok or data==nil then log('unavailable; defaults used: '..path);return settings end
    if type(data)~='string'or #data>MAX_BYTES then log('file exceeds 64 KiB or is unreadable; defaults used');return settings end
    local parsed,values=pcall(decode,data)
    if not parsed then log(tostring(values)..'; defaults used');return settings end
    local accepted,rejected,unknown=0,0,0
    for key,r in pairs(M.schema)do
        local v=values[key]
        if v~=nil then
            if r[2]=='boolean'then
                if type(v)=='boolean'then
                    settings[key]=v;accepted=accepted+1
                else
                    rejected=rejected+1
                    log(key..' must be true or false; default '..tostring(r[1])..' used')
                end
            elseif r[2]=='enum'then
                local allowed=false
                for choice in r[3]:gmatch('[^|]+')do if v==choice then allowed=true end end
                if allowed then settings[key]=v;accepted=accepted+1
                else rejected=rejected+1;log(key..' must be one of '..r[3]..'; default '..r[1]..' used')end
            elseif type(v)=='number'and v==v and math.abs(v)<math.huge and v>=r[2]and v<=r[3]then
                settings[key]=v;accepted=accepted+1
            else
                rejected=rejected+1
                log(key..' must be a finite number in ['..r[2]..', '..r[3]..']; default '..r[1]..' used')
            end
        end
    end
    for key in pairs(values)do
        if not M.schema[key] then unknown=unknown+1 end
    end
    if unknown>0 then log(unknown..' unknown setting(s) ignored; see config guide')end
    log('loaded once: '..path..'; accepted='..accepted..' rejected='..rejected..'; changes require game restart')
    return settings
end
-- Read once at startup, after JSON. Missing/invalid fields keep the JSON value.
-- No polling, native writes, game hooks, or file writes in this module.
function M.loadMenu(settings,path,reader,log)
    log=log or function(message)print('[PBZSlitheringSword] CONFIG MENU '..message..'\n')end
    local ok,data=pcall(reader or read,path)
    if ok and data==nil then return settings end
    if not ok or type(data)~='string'or #data>MAX_BYTES then log('unreadable or exceeds 64 KiB; JSON settings retained');return settings end
    local lookup,parsed,seen={},{},{}
    for key in pairs(M.menu)do lookup[key:lower()]=key end
    data=data:gsub('^\239\187\191','')
    for line in (data..'\n'):gmatch('(.-)\n')do
        line=line:gsub('[;#].*$','')
        local key,value=line:match('^%s*([%w_]+)%s*=%s*(.-)%s*$')
        if key then
            key=lookup[key:lower()]
            if key then
                if seen[key]then log('duplicate '..key..'; JSON settings retained');return settings end
                seen[key]=true;parsed[key]=value
            end
        elseif line:match('%S')then log('invalid line; JSON settings retained');return settings end
    end
    local accepted=0
    for key,value in pairs(parsed)do
        local r,m=M.schema[key],M.menu[key]
        local v
        if r[2]=='boolean'then
            local word=value:lower()
            if word=='on'or word=='true'or word=='yes'or word=='1'then v=true
            elseif word=='off'or word=='false'or word=='no'or word=='0'then v=false end
        else
            -- Decimal/exponent only; never evaluate expressions or accept hex.
            if value:match('^[+-]?%d*%.?%d+[eE]?[+-]?%d*$')then
                local n=tonumber(value)
                if n and n==n and math.abs(n)<math.huge then
                    v=(n-(m.offset or 0))/m.scale
                    if v<r[2]-1e-9 or v>r[3]+1e-9 then v=nil
                    else v=math.max(r[2],math.min(r[3],v))end
                end
            end
        end
        if v~=nil then settings[key]=v;accepted=accepted+1
        else log(key..' invalid or out of range; JSON value retained')end
    end
    log('loaded once; accepted='..accepted..'; changes require game restart')
    return settings
end
return M
