# 测试 / Testing

源码测试要求Python 3.12、Lua5.4的lupa、Node.js；GUI构建要求Windows .NET Framework C#编译器，音频DLL重建要求MSVC x64与Windows SDK。

```powershell
python -m pip install -r requirements-dev.txt
python tools/test.py
node tools/test_menu.cjs
python tools/verify_ink_frames.py
python tools/build_gui.py
```

`tools/test.py`执行真实Lua模块及模拟原生接口：势能、红蓝金、防反/追击、资源边界、架势、闪身、生命周期、失败恢复、输入归属与配置校验。生成 `artifacts/core-test.json`。它不要求开发者机器上的外部研究目录。`test_menu.cjs`验证24项菜单注册与单位/范围/默认值对应。

## 安装器回归

```powershell
python tests/test_install.py --mod-archive '<正式MOD ZIP>' --loader-archive '<锁定UE4SS ZIP>' --output '<新建测试目录>'
python tests/test_install_modmenu.py --mod-archive '<正式MOD ZIP>' --loader-archive '<锁定UE4SS ZIP>' --output '<另一新建目录>'
```

可指定 `--powershell pwsh.exe` 或 `powershell.exe`。测试只在隔离的假游戏文件夹中运行，替换夹具EXE参考哈希和限定进程枚举，不启动真实游戏。菜单前置正例是合成ZIP，不代表官方DLL已执行；UE4SS和MOD使用真实锁定包。覆盖首次安装、升级保留、单位迁移、缺失/过旧/冲突前置、哈希错误、重复键、运行进程、目录链接、三件动画安装/失败回滚/卸载等。

## 证据边界

离线通过证明指定逻辑、数据与文件事务；不证明所有原生Hook一定触发、所有敌人动作正确、所有MOD组合兼容或长时间稳定。既有战斗素材展示了主要机制，但本次1.0.0打包未把未执行的实战验收记为通过。特别是最新LT原生切入技和处决暂停红衰减等应在目标环境继续覆盖测试。

The standalone Lua, menu, package and installer checks do not depend on private research files. Installer tests use isolated fake game folders and synthetic Mods Menu success fixtures, with the real MOD and UE4SS packages. They validate logic and file transactions, not universal live-game compatibility. Latest native combat paths still require scenario-specific playtesting.


## 1.0.1 初始化卡顿修复验证

316个场景、6764条断言、32个Lua语法检查覆盖共享/专属钩子分别就绪、未持剑不查找或加载专属蓝图、首次持剑补齐、切回、死亡/换域及既有资源和清理行为。旧代码在新增回归下失败。本机玩家已确认此前“未拿灵蛇卡顿，拿过一次后消失”的场景在修复版不再出现；这不代表测量了所有硬件、MOD组合或全部战斗场景。

The first-use stutter fix passed 316 scenarios, 6,764 assertions and 32 Lua syntax checks. The local player confirmed the reported stutter is resolved. This is scenario-specific validation, not a frame-time benchmark or a guarantee for every hardware and MOD combination.
