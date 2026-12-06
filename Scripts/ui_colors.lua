-- Linear color channels in percent, shared by the HUD and pursuit prompt.
local M={}
M.groups={
    purple={66,18,100,100,'紫色势能'},
    red={100,13,22,100,'红色势能'},
    blue={12,50,100,100,'蓝色势能'},
    gold={100,72,12,100,'金色势能与充能'},
    choiceFill={92,62,100,100,'选择窗口填充'},
    choiceGlow={100,86,100,95,'选择窗口发光'},
    outline={45,20,63,95,'势能条轮廓'},
    base={7,4,12,95,'势能条底色'},
    label={78,62,92,100,'势能文字'},
    shadow={0,0,0,100,'势能文字阴影'},
    qteTimer={100,100,100,100,'追击倒计时'},
    qteShadow={0,0,0,100,'追击倒计时阴影'},
    qteGlyph={100,100,100,100,'追击按键图标'},
}
local LIMIT=8192
local CHANNELS={'R','G','B','A'}
function M.rgb(color)
    return {R=color.R,G=color.G,B=color.B,A=1}
end
local function defaults()
    local values={GlowOpacity=35}
    for key,group in pairs(M.groups)do
        values[key]={R=group[1]/100,G=group[2]/100,B=group[3]/100,A=group[4]/100}
    end
    return values
end
local function read(path)
    local file=io.open(path,'rb')
    if not file then return end
    local ok,text=pcall(file.read,file,LIMIT+1)
    file:close()
    assert(ok,'UI color file read failed')
    return text
end
function M.new(path,log,reader)
    local fields={GlowOpacity={'GlowOpacity'}}
    for key in pairs(M.groups)do
        for _,channel in ipairs(CHANNELS)do fields[key..channel]={key,channel}end
    end
    local palette={values=defaults(),rgb=M.rgb}
    function palette:update(now)
        if self.checkedAt and now>=self.checkedAt and now-self.checkedAt<1 then return end
        self.checkedAt=now
        local ok,text=pcall(reader or read,path)
        if ok and text==self.lastText then return end
        local parsed,values=pcall(function()
            assert(ok,'UI color file read failed')
            local nextValues=defaults()
            if text==nil then return nextValues end
            assert(type(text)=='string'and #text<=LIMIT,'UI color file exceeds 8 KiB')
            local seen={}
            for line in (text:gsub('^\239\187\191','')..'\n'):gmatch('([^\r\n]*)[\r\n]')do
                line=line:gsub('[;#].*$',''):match('^%s*(.-)%s*$')
                if line~=''then
                    local key,value=line:match('^(%w+)%s*=%s*(.-)%s*$')
                    assert(key,'invalid UI color setting')
                    local field=fields[key]
                    if field then
                        local number=tonumber(value)
                        assert(not seen[key]and number and number==number and number>=0 and number<=100,
                            'invalid UI color value for '..key)
                        seen[key]=true
                        if field[2]then nextValues[field[1]][field[2]]=number/100
                        else nextValues.GlowOpacity=number end
                    end
                end
            end
            return nextValues
        end)
        if not parsed then
            if self.lastError~=tostring(values)then log('UI colors failed: '..tostring(values));self.lastError=tostring(values)end
            return
        end
        self.values=values;self.lastText=text;self.lastError=nil
    end
    return palette
end
return M
