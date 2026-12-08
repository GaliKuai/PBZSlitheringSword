"use strict";
const menu = globalThis.PBZModsMenu;
if (!menu || typeof menu.register !== "function") throw new Error("灵蛇软剑闪身调速需要 Mods Menu 1.3.0");
const result = menu.register({
    id: "PBZSlitheringDodge",
    title: { en: "Slithering Sword Dodge", "zh-Hans": "灵蛇软剑 · 闪身调速" },
    description: { en: "Motion speed changes apply to the next dodge.", "zh-Hans": "约一秒读取，下一次闪身生效；100%为当前版本速度，数值越低越慢。" },
    file: "PBZSlitheringDodge.txt", store: "mods",
    settings: [
        { key: "DodgeSpeed", type: "number", min: 50, max: 200, step: 5, default: 100,
          slider: true, suffix: "%", label: "闪身速度",
          help: "50%～200%，100%保持当前速度。原生无敌与完美闪避窗口随闪身速度同比缩放。当前动作不受保存影响。" },
        { key: "ReturnSpeed", type: "number", min: 50, max: 200, step: 5, default: 100,
          slider: true, suffix: "%", label: "回正速度",
          help: "50%～200%，数值越低，回到架势的混合越缓慢。只调回正过渡，不额外增加无敌或完闪时长。" },
    ],
});
if (!result.ok) throw new Error("灵蛇软剑闪身菜单注册失败 " + JSON.stringify(result.issues));
exports.ready = true;
exports.stop = function () { menu.unregister("PBZSlitheringDodge"); exports.ready = false; };
