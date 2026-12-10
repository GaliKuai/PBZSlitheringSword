# 安装、升级与卸载 / Install, upgrade & remove

## 自动安装

先读根目录 `AGENTS.md`，运行 `install.ps1 -Mode Diagnose`。安装器支持 `Install`、`Diagnose`、`Rollback`；不传GameRoot时从Steam注册表与库清单寻找唯一游戏目录。找不到时用Steam“浏览本地文件”的根目录作 `-GameRoot`。

```powershell
powershell.exe -NoProfile -File .\install.ps1 -Mode Diagnose
powershell.exe -NoProfile -File .\install.ps1 -GameRoot '<PBZ游戏根目录>'
```

缺官方Mods Menu时提供 `-ModMenuArchivePath '<官方主包ZIP>'`；离线MOD与UE4SS包分别通过 `-ArchivePath`、`-LoaderArchivePath` 指定。所有下载按仓库锁定SHA检查。Nexus官方登录/下载限制需由用户处理，不能保证所有账号完全无人值守。

## 手动与管理器

1. 退出游戏和管理器，备份本MOD、JSON、菜单TXT与三件动画。
2. 安装对应PBZ专用UE4SS；必须含 `Mods/shared/UEHelpers/UEHelpers.lua`。已有完整可用前置不覆盖。
3. 从官方Nexus149安装Mods Menu 1.3.0+；本包不附框架或hid.dll。
4. 解压MOD ZIP。将包内 `platform` 与 `ProjectPBZ` 合并至游戏根目录；**升级时保留已有 `config.json`，不要用默认值覆盖**。已有菜单TXT保留。动画应在 `ProjectPBZ/Content/Paks/~mods/`，菜单插件在 `ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/PBZSlitheringSword/main.js`。
5. UE MM用户在原条目导入ZIP更新，确认唯一启用副本；配置备份单独恢复，不把TXT纳入受管默认覆盖。安装器不会绕过管理器的持久记录。
6. 从Steam启动，装备灵蛇软剑，检查势能条、B架势、闪身和菜单。配置保存后完全重启。

Manual installation: install the matching PBZ UE4SS (including shared UEHelpers) and official Mods Menu first. Merge the release ZIP's `platform` and `ProjectPBZ` folders into the game root. Preserve an existing `config.json` and all menu TXT files when upgrading. For manager-owned installs, update the original manager entry and retain a single enabled copy.

## 文件归属

- 本体：`platform/steam/ue4ss/Mods/PBZSlitheringSword/`
- 插件：`ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/PBZSlitheringSword/`
- 动画：`ProjectPBZ/Content/Paks/~mods/PBZSlitheringSidestep_P.pak`、`.utoc`、`.ucas`
- 玩家设置：`ProjectPBZ/Content/Paks/~mods/PBZSlitheringSword.txt`
- 不属于本MOD：UE4SS、UEHelpers、Mods Menu框架、hid.dll、其他MOD及存档。

ZIP不含玩家TXT，首次安装器按schema从有效JSON生成。手动初装没有TXT时Lua沿用默认/JSON，菜单保存后建立TXT。

## 回滚与卸载

```powershell
powershell.exe -NoProfile -File .\install.ps1 -Mode Rollback -GameRoot '<PBZ游戏根目录>'
```

安装器备份在 `platform/steam/.PBZSlitheringSword-backups`，还原本体和自有外部文件，保留共享前置与玩家TXT。手动卸载时先退出游戏，移出上列本体、插件和三件动画；TXT可以保留以便下次安装。管理器安装通过原管理器禁用/卸载。不要删除整个 `~mods`、`ue4ss` 或 `PBZModsMenu`。

Rollback restores the previous MOD, plugin and animation files. Shared prerequisites and player settings remain. Manual removal should target only the owned paths above; do not delete an entire shared MOD directory.
