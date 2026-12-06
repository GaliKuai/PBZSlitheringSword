"use strict";

const menu = globalThis.PBZModsMenu;
if (!menu || typeof menu.register !== "function") {
    throw new Error("灵蛇软剑界面微调需要 Mods Menu 1.3.0");
}
const id = "PBZSlitheringHUD";
const result = menu.register({
    id,
    title: { en: "Slithering Sword · HUD", "zh-Hans": "灵蛇软剑 · 界面微调" },
    description: { en: "HUD placement updates within one second.", "zh-Hans": "调整约一秒内生效。关闭菜单后查看势能条与原生血条的对齐。" },
    file: "PBZSlitheringHUD.txt",
    store: "mods",
    settings: [
        { key: "OffsetX", type: "number", min: -2000, max: 4000, step: 1, default: 158, slider: false,
            label: { en: "Horizontal position", "zh-Hans": "横向位置" },
            help: { en: "Lower moves left. Higher moves right.", "zh-Hans": "数值减小向左，增大向右。每次移动一个参考像素。" } },
        { key: "OffsetY", type: "number", min: -2000, max: 4000, step: 1, default: 970, slider: false,
            label: { en: "Vertical position", "zh-Hans": "纵向位置" },
            help: { en: "Lower moves up. Higher moves down.", "zh-Hans": "数值减小向上，增大向下。" } },
        { key: "Slant", type: "number", min: -65, max: 0, step: 1, default: -45, slider: false,
            label: { en: "Edge angle", "zh-Hans": "斜边角度" },
            help: { en: "-45 follows the native diamond. 0 gives vertical edges.", "zh-Hans": "默认 -45° 贴合原生菱形右下侧。0° 为直边。" } },
    ],
});
if (!result.ok) throw new Error("灵蛇软剑界面菜单注册失败 " + JSON.stringify(result.issues));
exports.ready = true;
exports.stop = function () {
    menu.unregister(id);
    exports.ready = false;
};
