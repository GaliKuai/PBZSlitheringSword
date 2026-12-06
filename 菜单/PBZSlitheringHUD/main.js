"use strict";
const menu = globalThis.PBZModsMenu;
if (!menu || typeof menu.register !== "function") throw new Error("灵蛇软剑界面颜色需要 Mods Menu 1.3.0");
const groups = [
    ["purple", "紫色势能", 66, 18, 100, 100],
    ["red", "红色势能", 100, 13, 22, 100],
    ["blue", "蓝色势能", 12, 50, 100, 100],
    ["gold", "金色势能与充能", 100, 72, 12, 100],
    ["choiceFill", "选择窗口填充", 92, 62, 100, 100],
    ["choiceGlow", "选择窗口发光", 100, 86, 100, 95],
    ["outline", "势能条轮廓", 45, 20, 63, 95],
    ["base", "势能条底色", 7, 4, 12, 95],
    ["label", "势能文字", 78, 62, 92, 100],
    ["shadow", "势能文字阴影", 0, 0, 0, 100],
    ["qteTimer", "追击倒计时", 100, 100, 100, 100],
    ["qteShadow", "追击倒计时阴影", 0, 0, 0, 100],
    ["qteGlyph", "追击按键图标", 100, 100, 100, 100]
];
const settings = [];
for (const [key, label, ...defaults] of groups) {
    settings.push({ type: "heading", id: key, label });
    for (const [index, channel] of [..."RGBA"].entries()) {
        settings.push({ key: key + channel, type: "number", min: 0, max: 100, step: 1,
            default: defaults[index], slider: true, suffix: "%",
            label: ["红", "绿", "蓝", "透明度"][index],
            help: (channel === "A" ? "数值越高越不透明。" : "线性色彩强度，0～100。") + "约一秒生效。" });
    }
}
settings.push({ key: "GlowOpacity", type: "number", min: 0, max: 100, step: 1, default: 35,
    slider: true, suffix: "%", label: "金色就绪发光强度", help: "跟随当前势能颜色，调整发光透明度。" });
const result = menu.register({
    id: "PBZSlitheringHUD", title: { en: "Slithering Sword UI Colors", "zh-Hans": "灵蛇软剑 · 界面颜色" },
    description: { en: "Color changes apply within one second.", "zh-Hans": "各组可调红绿蓝和透明度，约一秒生效。位置已固定，关闭菜单查看效果。" },
    file: "PBZSlitheringColors.txt", store: "mods", settings,
});
if (!result.ok) throw new Error("灵蛇软剑颜色菜单注册失败 " + JSON.stringify(result.issues));
exports.ready = true;
exports.stop = function () { menu.unregister("PBZSlitheringHUD"); exports.ready = false; };
