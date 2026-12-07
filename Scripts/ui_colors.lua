-- Locked UI palette approved by the player. No files, polling or menu dependency.
local M={}
M.groups={
    purple={91,57,154,100,'紫色势能'},
    red={133,0,18,100,'红色势能'},
    blue={21,19,161,100,'蓝色势能'},
    gold={175,176,49,100,'金色势能与充能'},
    choiceFill={238,130,238,100,'蓄势轻微提亮参考色'},
    choiceGlow={0,0,0,100,'蓄势水墨边框'},
    outline={175,168,160,100,'势能条轮廓'},
    base={0,0,0,60,'势能条底色'},
    label={229,206,246,100,'势能文字'},
    shadow={0,0,0,100,'势能文字阴影'},
    qteTimer={255,255,255,100,'追击倒计时'},
    qteShadow={0,0,0,100,'追击倒计时阴影'},
    qteGlyph={255,255,255,100,'追击按键图标'},
}
function M.rgb(color)
    return {R=color.R,G=color.G,B=color.B,A=1}
end
local function linear(byte)
    local value=byte/255
    if value<=.04045 then return value/12.92 end
    return ((value+.055)/1.055)^2.4
end
function M.new()
    local values={GlowOpacity=35}
    for key,group in pairs(M.groups)do
        values[key]={R=linear(group[1]),G=linear(group[2]),B=linear(group[3]),A=group[4]/100}
    end
    return {values=values,rgb=M.rgb}
end
return M
