"use strict";
const menu = globalThis.PBZModsMenu;
if (!menu || typeof menu.register !== "function") throw new Error("灵蛇软剑界面颜色需要 Mods Menu 1.3.0");
const groups = [
    ["purple", "紫色势能", 212, 118, 255, 100],
    ["red", "红色势能", 255, 101, 129, 100],
    ["blue", "蓝色势能", 97, 188, 255, 100],
    ["gold", "金色势能与充能", 255, 221, 97, 100],
    ["choiceFill", "蓄势轻微提亮参考色", 246, 206, 255, 100],
    ["choiceGlow", "蓄势水墨边框", 0, 0, 0, 95],
    ["outline", "势能条轮廓", 179, 124, 208, 95],
    ["base", "势能条底色", 75, 56, 97, 95],
    ["label", "势能文字", 229, 206, 246, 100],
    ["shadow", "势能文字阴影", 0, 0, 0, 100],
    ["qteTimer", "追击倒计时", 255, 255, 255, 100],
    ["qteShadow", "追击倒计时阴影", 0, 0, 0, 100],
    ["qteGlyph", "追击按键图标", 255, 255, 255, 100]
];
const settings = [];
settings.push({ type: "heading", id: "inkSize", label: "烟墨特效大小（实时生效）" });
settings.push({ key: "InkSpread", type: "number", min: 1, max: 5, step: 1, default: 3,
    slider: true, suffix: "倍", label: "墨迹向外扩散范围", help: "1～5倍，当前默认3倍。几秒内生效，势能条本体保持原大小。" });
settings.push({ key: "InkThickness", type: "number", min: 1, max: 4, step: 1, default: 2,
    slider: true, suffix: "倍", label: "墨丝笔触粗细", help: "1～4倍，当前默认2倍。几秒内生效，关闭菜单查看蓄势或充金满未松手效果。" });
for (const [key, label, ...defaults] of groups) {
    settings.push({ type: "heading", id: key, label });
    for (const [index, channel] of [..."RGBA"].entries()) {
        settings.push({ key: key + channel, type: "number", min: 0, max: channel === "A" ? 100 : 255, step: 1,
            default: defaults[index], slider: true, suffix: channel === "A" ? "%" : "",
            label: ["红", "绿", "蓝", "透明度"][index],
            help: (channel === "A" ? "数值越高越不透明。" : "标准 RGB 数值，0～255，可直接填写画图或取色器的对应通道。") + "约一秒生效。" });
    }
}
settings.push({ key: "GlowOpacity", type: "number", min: 0, max: 100, step: 1, default: 35,
    slider: true, suffix: "%", label: "金色就绪发光强度", help: "跟随当前势能颜色，调整发光透明度。" });
const result = menu.register({
    id: "PBZSlitheringHUD", title: { en: "Slithering Sword UI Colors", "zh-Hans": "灵蛇软剑 · 界面颜色" },
    description: { en: "Color changes apply within one second.", "zh-Hans": "各组可调红绿蓝和透明度，约一秒生效。位置已固定，关闭菜单查看效果。" },
    file: "PBZSlitheringColorsRGB.txt", store: "mods", settings,
});
if (!result.ok) throw new Error("灵蛇软剑颜色菜单注册失败 " + JSON.stringify(result.issues));
exports.ready = true;
exports.stop = function () { menu.unregister("PBZSlitheringHUD"); exports.ready = false; };
