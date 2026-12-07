-- RGB uses standard sRGB bytes (0..255). Opacity remains a percentage.
local M={}
M.groups={
    purple={212,118,255,100,'紫色势能'},
    red={255,101,129,100,'红色势能'},
    blue={97,188,255,100,'蓝色势能'},
    gold={255,221,97,100,'金色势能与充能'},
    choiceFill={246,206,255,100,'蓄势轻微提亮参考色'},
    choiceGlow={0,0,0,95,'蓄势水墨边框'},
    outline={179,124,208,95,'势能条轮廓'},
    base={75,56,97,95,'势能条底色'},
    label={229,206,246,100,'势能文字'},
    shadow={0,0,0,100,'势能文字阴影'},
    qteTimer={255,255,255,100,'追击倒计时'},
    qteShadow={0,0,0,100,'追击倒计时阴影'},
    qteGlyph={255,255,255,100,'追击按键图标'},
}
local LIMIT=8192
local CHANNELS={'R','G','B','A'}
function M.rgb(color)
    return {R=color.R,G=color.G,B=color.B,A=1}
end
local function linear(byte)
    local value=byte/255
    if value<=.04045 then return value/12.92 end
    return ((value+.055)/1.055)^2.4
end
local function defaults()
    local values={GlowOpacity=35,InkSpread=3,InkThickness=2}
    for key,group in pairs(M.groups)do
        values[key]={R=linear(group[1]),G=linear(group[2]),B=linear(group[3]),A=group[4]/100}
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
function M.new(path,log,reader,legacyPath)
    local fields={GlowOpacity={'GlowOpacity'},InkSpread={'InkSpread'},InkThickness={'InkThickness'}}
    for key in pairs(M.groups)do
        for _,channel in ipairs(CHANNELS)do fields[key..channel]={key,channel}end
    end
    local palette={values=defaults(),rgb=M.rgb}
    function palette:update(now)
        if self.checkedAt and now>=self.checkedAt and now-self.checkedAt<1 then return end
        self.checkedAt=now
        local ok,text=pcall(reader or read,path)
        if ok and text==nil and legacyPath and not reader then
            ok,text=pcall(read,legacyPath)
            if ok and text~=nil then text='ColorFormat=1\n'..text:gsub('^\239\187\191','') end
        end
        if ok and text==self.lastText then return end
        local parsed,values=pcall(function()
            assert(ok,'UI color file read failed')
            local nextValues=defaults()
            if text==nil then return nextValues end
            assert(type(text)=='string'and #text<=LIMIT,'UI color file exceeds 8 KiB')
            local seen,raw={},{}
            for line in (text:gsub('^\239\187\191','')..'\n'):gmatch('([^\r\n]*)[\r\n]')do
                line=line:gsub('[;#].*$',''):match('^%s*(.-)%s*$')
                if line~=''then
                    local key,value=line:match('^(%w+)%s*=%s*(.-)%s*$')
                    assert(key,'invalid UI color setting')
                    local field=fields[key]
                    if field or key=='ColorFormat'then
                        local number=tonumber(value)
                        assert(not seen[key]and number and number==number and number>=0 and number<math.huge,
                            'invalid UI color value for '..key)
                        seen[key]=true
                        raw[key]=number
                    end
                end
            end
            assert(raw.ColorFormat==nil or raw.ColorFormat==1 or raw.ColorFormat==2,'unsupported UI color format')
            for key,number in pairs(raw)do
                local field=fields[key]
                if field then
                    local rgb=field[2] and field[2]~='A'
                    local maximum=key=='InkSpread'and 5 or key=='InkThickness'and 4 or rgb and raw.ColorFormat~=1 and 255 or 100
                    assert(number<=maximum,'invalid UI color value for '..key)
                    if key=='InkSpread'or key=='InkThickness'then
                        assert(number>=1 and number%1==0,'ink sizes require integer presets')
                    end
                    if field[2]then
                        nextValues[field[1]][field[2]]=rgb and raw.ColorFormat~=1 and linear(number) or number/100
                    else nextValues[field[1]]=number end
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
