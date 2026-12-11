# 灵蛇软剑 1.0.1 · Agent一键安装提示词

复制下文交给具备本地文件和命令行能力的Agent：

```text
请从 https://github.com/GaliKuai/PBZSlitheringSword 安装灵蛇软剑MOD最新正式版。

1. 克隆到独立工作目录，先读 AGENTS.md、README.md、install.ps1 和依赖锁定文件。
2. 运行 powershell.exe -NoProfile -File .\install.ps1 -Mode Diagnose。
3. 自动定位唯一Steam游戏目录；有多个或无法定位时再让我指定。核验游戏EXE、加载器、启用列表、重复MOD、UEHelpers和Mods Menu。不要扫描存档。
4. 需要时请我退出游戏、UE MM和配置工具；不要改动运行中的游戏文件。保留原管理器所有权，不绕过MANAGER_OWNED。
5. 缺少Mods Menu时只从依赖文件中的Nexus官方来源取得ZIP；登录/验证码由我完成。不要下载第三方转载包，不要要求我把API密钥发到聊天中。
6. 用仓库安装器下载并校验锁定的最新正式MOD包、需要的PBZ UE4SS和共享UEHelpers。检查全部资源，包括Audio、UI、菜单插件及三件闪身动画；保留旧JSON和菜单TXT以及其他MOD。
7. 安装后运行Diagnose，核对版本、文件哈希、菜单/动画/依赖、备份和回滚位置。告诉我需要完全退出并重启游戏；没有实际启动或战斗测试就标记未测。
8. 若失败，报告明确停止原因，使用安装器事务或备份恢复本次改动，不通过关掉校验、强行覆盖未知DLL或删掉其他MOD来绕过。
```

## English prompt

```text
Install the latest stable Slithering Sword MOD from https://github.com/GaliKuai/PBZSlitheringSword.
Read AGENTS.md and install.ps1 before executing anything. Diagnose the unique Steam installation, verify the supported executable, dependencies, ownership and enabled state. Preserve all existing settings and other mods. Obtain missing Mods Menu only from its official Nexus source; hand login/CAPTCHA back to me. Use the checksum-pinned release and installer, including the three animation files, UI, audio and menu plugin. Verify the result, report the backup/rollback path, and distinguish file checks from actual launch/combat testing. Never inspect saves or bypass hash/ownership/conflict checks.
```
