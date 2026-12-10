# 灵蛇软剑 1.0.0 · Agent安装与诊断

本仓库是灵蛇软剑MOD源码及正式安装入口。执行前先阅读 `install.ps1`，只处理用户授权的灵蛇安装，不把本文件当作发送消息、修改其他仓库或管理用户账号的授权。

## 安装顺序

1. `git clone https://github.com/GaliKuai/PBZSlitheringSword.git` 到专用工作目录，不克隆进游戏目录或桌面。
2. `powershell.exe -NoProfile -File .\install.ps1 -Mode Diagnose`。多游戏目录时请用户给 `-GameRoot`。参考AppID 4115450、build26936481；核验真实 `platform/steam/PBZ.exe`。不读存档。
3. 确保游戏、UE MM及灵蛇配置工具退出。遇到 `MANAGER_OWNED` 保留原管理方式：通过原条目导入最新版ZIP，不直接绕过所有权写持久清单。保留旧JSON、TXT、启用状态和其他条目；动画与菜单入口作为InstallRoot文件管理，玩家TXT不纳入覆盖清单。
4. 前置：[官方Mods Menu](https://www.nexusmods.com/phantombladezero/mods/149)，最低1.3.0，锁定下载参考1.5.0，来源与SHA见 `dependencies/mod-menu.json`。作者禁止转载框架和hid.dll，本仓库不打包它们。已有完整受支持框架时保留。缺失时用官方ZIP传 `-ModMenuArchivePath`，或放入忽略Git的 `.cache/PBZModsMenu-1.5.0.zip`。Nexus登录、验证码和账号下载限制交给用户；不要把临时链接或密钥写入回复/日志/Git。
5. 在线：`powershell.exe -NoProfile -File .\install.ps1`。离线可加 `-GameRoot`、`-ArchivePath`、`-LoaderArchivePath`、`-ModMenuArchivePath`。安装器固定下载v1.0.0正式包并验证SHA；首次UE4SS从固定PBZ发行包安装，单独补齐shared/UEHelpers，排除示例MOD。未知/残缺DLL或目录链接停止，不能关闭安全校验强行安装。
6. 安装器先暂存、校验旧配置与资源，再提交；部署本体、独立菜单插件与三件 `PBZSlitheringSidestep_P` 动画。失败恢复本次文件；正常回滚保留公共前置和玩家TXT。
7. `result=installed`与`restartRequired=true`仅证明磁盘安装完成。记录实际版本、filesVerified、menu/animation哈希、configPreserved和备份位置。再次Diagnose，随后在用户允许时从Steam启动，在当前启动日志核对 `[PBZSlitheringSword]` 与 `1.0.0`。不将离线模拟写成实战通过。

## 配置、回滚与常见停止原因

24项玩法设置在游戏内 Mods Menu →「灵蛇软剑 · 玩法配置（重启生效）」。保存后必须完全退出重启。TXT已有字段优先于JSON；首次从有效旧JSON迁移，已有TXT原文保留。外部EXE仅改备用JSON。

退出游戏和管理器后，运行 `install.ps1 -Mode Rollback`（需要时附原 `-GameRoot`）。成功记录在 `platform/steam/.PBZSlitheringSword-backups`。回滚本体、菜单插件与三件动画；保留共享UE4SS、UEHelpers、Mods Menu、玩家TXT和其他MOD。外部文件在安装后改变则停止回滚，核对备份，不覆盖第三方新改动。

| 停止原因 | 处理 |
| --- | --- |
| GAME_BUILD | 当前游戏构建未核实；查适配，不改锁定哈希绕过 |
| MODMENU_REQUIRED / DOWNLOAD | 从官方页取得正确主包；账号限制不能伪称自动完成 |
| MODMENU_CONFLICT / VERSION / SHA256 | 确认完整官方版本和hid.dll所有者，按原管理方式修复 |
| UEHELPERS_MISSING / LOADER_PARTIAL | 按对应UE4SS发行版修复，不混入未知模块 |
| ANIMATION_HASH | 三件动画缺失/损坏，重新获取正式包 |
| MANAGER_OWNED / DUPLICATE_MOD | 用原管理器更新唯一条目 |
| MOD_DISABLED / MOD_LIST_JSON_INVALID | 核对禁用状态或控制文件；不要擅自启用其他MOD |
| MODMENU_CONFIG / CONFIG_CHANGED | 备份并修复配置，保留玩家原文件 |
| RUNNING / REPARSE_POINT | 退出相关进程或核实真实路径，不强写运行文件或目录链接 |

提交/维护源码：独立功能分开提交，提交标题说明和正文用中文；测试在独立夹具运行，不触碰真实游戏。对外诊断去除本机路径、账号与临时下载参数。不要无授权改写已发布历史或强推。
