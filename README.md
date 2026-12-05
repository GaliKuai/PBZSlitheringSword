# 灵蛇软剑 · 势能重制

自制 UE4SS MOD，开发版本 0.1.0-dev。规则以 [设计记录](docs/设计规则.md) 为准；数值为可配置初值，不作为平衡定案。

开发中的源码与离线测试不等于已通过游戏战斗验收。每个原生接口的证据级别记录在 `docs/原生接入.md`，开发记录在 `docs/开发日志.md`。

配置工具只在保存时修改本 MOD 的 `config.json`，修改后重启游戏生效。不要与 Nexus 1063、1342、963 等改写灵蛇输入或势能的 MOD 同时启用。参考包只用于研究，不随本仓库分发。

运行离线测试：`python tools/test.py`；构建配置工具：`python tools/build_gui.py`。需要本机已有的 Lua 5.4（通过 lupa）与 Windows .NET Framework 编译器。
