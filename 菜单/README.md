# 游戏内 Mod Menu 入口

当前入口`PBZSlitheringSword/main.js`注册「灵蛇软剑 · 玩法配置（重启生效）」，保存到`~mods/PBZSlitheringSword.txt`，23项数值与B开关均需保存后完全退出并重启游戏生效。没有热更新项；标题、每项帮助、修改提示均提醒玩家。生成器`tools/build_menu.py`从Lua schema生成默认值/范围与单位换算，避免两套默认值漂移。详见`docs/ModMenu配置.md`。

2026-12-08已按玩家要求撤下PBZSlitheringDodge游戏内菜单。安装或打包时不要从旧发布包恢复`PBZModsMenu/Mods/PBZSlitheringDodge/main.js`。

保留PBZSlitheringDodge.txt默认模板与运行时读取模块，以免下架菜单改变已有动作表现；升级应保留玩家实际文件，不覆盖成默认100/100。本机当前为闪身90、回正80。
