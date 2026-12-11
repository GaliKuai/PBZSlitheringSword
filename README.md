# 灵蛇软剑 · 势能重制 / Slithering Sword — Momentum Rework

**1.0.1 修复：** 首次持用灵蛇前，专属 Hook 不再每秒反复初始化，修复“未拿灵蛇时出现间断卡顿，先拿一次再切回就消失”的问题。本机玩家已确认该场景修复。共享输入、追击和处决监听照常注册；切刀后的蓝金状态、资源保护与清理保留。

**1.0.1 fix:** Prevents repeated sword-specific hook initialization before first use. Fixes intermittent stutter that disappeared after equipping the sword once, confirmed by the local player. Shared listeners and cross-weapon cleanup remain active.

**1.0.1 · Phantom Blade Zero · Windows / Steam · UE4SS Lua MOD**

把防守转成资源，再选择追击、软剑快攻、切刀增伤或一次重击爆发。常驻架势、交替闪身、三格势能和红蓝金路线组成一套完整循环。

Build momentum through precise defense, then spend it on a Phantom Edge follow-up, faster sword attacks, a stronger weapon switch, or a heavy burst. Includes a toggleable stance, alternating sidesteps, a three-segment meter and red / blue / gold states.

## 下载与安装 / Download & install

- [最新版 Release](https://github.com/GaliKuai/PBZSlitheringSword/releases/latest)：下载 `SlitheringSword_1.0.1_Mod_Only.zip`。包内包含MOD本体、闪身动画、配置工具和本MOD的菜单插件。
- [Agent 安装说明](AGENTS.md) · [可直接复制的安装提示词](AGENT_INSTALL_PROMPT.md) · [安装与回滚](docs/INSTALL.md)
- 前置：PBZ专用UE4SS，以及官方 [Mods Menu](https://www.nexusmods.com/phantombladezero/mods/149) 1.3.0或更新版本。安装器锁定的官方菜单下载参考为1.5.0。
- 本包不转载 Mods Menu 框架或 `hid.dll`。缺前置时，Agent可使用官方ZIP或已有安装；Nexus登录/下载权限仍由用户账号决定。

**交给Agent安装：**

```text
请从 https://github.com/GaliKuai/PBZSlitheringSword 安装灵蛇软剑MOD最新正式版。
先阅读仓库 AGENTS.md 与 install.ps1，运行 Diagnose，定位唯一Steam游戏目录。
按说明准备官方前置、校验Release哈希、备份并保留我的配置，完成后核验并报告回滚位置。
不要扫描或修改存档，不要覆盖其他MOD，不要把未执行的战斗测试写成通过。
```

For an AI-assisted install, give your agent this repository URL and ask it to follow `AGENTS.md`. The installer locates the Steam game, validates the supported executable, verifies pinned downloads, preserves settings, and records a rollback backup. Manual instructions are in [docs/INSTALL.md](docs/INSTALL.md).

## 操作 / Controls

按游戏当前绑定的动作键识别输入；下表为默认手柄键位。

| 默认输入 | 效果 / Action |
| --- | --- |
| B | 进入 / 退出常驻架势；toggle persistent stance |
| LB 点按 | 原生精防；tap for precise defense |
| RB（架势中） | 手动左右交替闪身；alternating manual sidestep |
| LB + Y | 「以柔克刚」完美防反；native perfect counter |
| QTE 提示键 | 有效窗口内接影之武装追击；compatible Phantom Edge follow-up |
| 满格防反选择窗口内 B | 五连剑舞并转红；five-hit dance into red |
| 选择窗口内切换主武器 | 转蓝交给切入武器；switch into blue |
| 蓝色满格待启动时按住防御，再蓄满松开 | 转金；hold defense to charge, release when full |
| LT 绝技成功起手 | 补满紫色并开放 B / 切刀转色；fill purple and offer red / blue |

原版长按防御进架势仍可用。常驻架势可移动，格挡和闪身后续接架势；攻击、跳跃、蹲伏、切刀等动作退出。手动闪身没有本MOD另加的杀气费用；不会替玩家自动闪避。

Native hold-to-defend remains available. Movement does not cancel toggle stance, and the stance resumes after defense or a sidestep. Attacks, jumps, crouches and weapon switches exit it. Sidesteps are manual and add no extra MOD-specific stamina cost.

## 势能循环 / Momentum loop

所有数值均为默认值，可在菜单内调整。

### 紫色：防守攒势 / Purple: build momentum

左下杀气条下方新增三格势能，每格100、总量300。普通精防和完美闪避各加25；完美应对蓝光 / 红光各加50，同一次事件不与普通奖励重复结算。持灵蛇时，普通处决起手恢复50。每跨过一格有声音提示。

势能**严格超过100**时，合格软剑攻击获得20%被动攻速；正好100不生效。此加成不加速普通处决、追击和闪避。

The meter has three 100-point segments. Precise defense and perfect dodges grant 25; perfect blue / red responses grant 50 without double-counting the basic reward. A normal execution started with the sword restores 50. Eligible sword attacks gain **20% speed only above 100 momentum**; dodges, follow-ups and normal executions are excluded.

### 完美防反与追击 / Perfect counter & follow-up

使用原版「以柔克刚」触发完美防反。两格及以上并装备兼容影之武装时，可按敌人头上的QTE接同目标原生追击，消耗一格。有效输入先扣100，原生起手前失败返还；已确认起手后的取消不退款。默认最大距离8米。优先当前影武槽，当前槽无原生追击时尝试另一槽。

支持具备原生气劲流转追击的近战或远程武装。妙手飞刀按目标类别选择近程 / 远程段；血滴子、游龙叉、虎炮使用各自原生追击段，**不接入血滴子和游龙叉的特殊处决**。雷霆枪追击对齐主动画起点，跳过前置停顿。接受MOD追击输入后的0.3游戏秒内保护暗源扣费，之后恢复原费用。

At two or more segments, a perfect native counter can offer the equipped compatible Phantom Edge's native follow-up on the same target. It costs 100 momentum, refunded only if startup fails. Default range is 8 m. Current slot has priority; the other slot is considered when necessary. Compatibility depends on native follow-up data, not a blanket melee-only rule. Special executions for the Blood Dripper and Dragon Fork are excluded. A 0.3-second resource-protection window covers the accepted MOD follow-up input.

### 三格选择 / Full-meter choice

满三格完美防反且兼容武装条件成立后，紫条提亮并出现水墨提示，默认1秒内选择：追击、B剑舞转红、切刀转蓝。原版判定和武装兼容条件仍适用。

At three segments, a qualifying perfect counter opens a short choice window: follow-up, B for red, or weapon switch for blue. Native eligibility and equipment requirements still apply.

### 红色「游若灵蛇」 / Red: Flowing Serpent

B接五连剑舞，起手到收招提供保护，剑舞收招后默认2秒接招。第一记合格软剑攻击启动衰减，满条默认12秒。剑舞与红色软剑攻击基础速度×1.5，与超过100势能的被动乘算：默认可达×1.8。原生软剑重击的杀气费用默认减免100%。

红色衰减期间处决起手补50；处决演出中暂停衰减，结束或取消后继续，不补扣演出时间。**红色不能转金。**

B launches the five-hit dance into red. Eligible attacks use a base ×1.5 speed multiplier, stacking multiplicatively with the passive bonus (×1.8 above 100). Native sword heavy-attack stamina cost is reduced by 100% by default. There is a 2-second post-dance activation window and a 12-second full-meter drain. Executions restore 50 and pause red drain during their animation. **Red-to-gold is disabled.**

### 蓝色「绵里藏针」 / Blue: Hidden Needle

切进来的主武器获得默认生命伤害、敌方杀气伤害各+50%，切手技也享受。切手技不启动持续衰减，收招后默认2秒接招；第一记合格攻击起手后开始消耗，满条默认12秒。再次切刀取消蓝色。

The switched-in main weapon gains +50% health and enemy-stamina damage, including its switch-in attack. That attack does not start the drain. The next eligible attack activates it within a 2-second window; a full meter lasts 12 seconds. Another weapon switch cancels blue.

### 金色「势大力沉」 / Gold: Crushing Force

仅在**满三格蓝色待启动**时，按住防御默认0.6秒蓄满，再松开生效。最多保留10秒，合格伤害×3；确认有效生命或敌方杀气伤害后扣一格，最多三次结算。每次扣格后0.3秒内的后续命中继续增伤且不重复扣格，适合多段招式；最后一格同样适用。切刀可带走剩余金色。

Only full blue momentum in its pending state can charge gold. Hold defense for 0.6 seconds, then release at full charge. Gold lasts up to 10 seconds and multiplies eligible damage by 3. Each confirmed damage group spends one segment; hits within 0.3 seconds of a spend share its bonus without another spend, including the last segment. Remaining gold survives weapon switching.

### LT捷径 / LT shortcut

灵蛇LT绝技实际成功起手即补满紫色并开放选择。绝技期间B接剑舞转红，或切刀转蓝；正常结束后默认再留1秒。失败起手不补满；此捷径不额外开放影武追击。

A successful native LT startup fills purple and opens red / blue selection. Press B for the dance or switch weapons for blue. The choice remains during the ultimate and for 1 second after a normal end. Failed startups grant nothing; this shortcut does not independently offer a follow-up.

## 配置 / Configuration

游戏设置 → Mods Menu → **灵蛇软剑 · 玩法配置（重启生效）**。提供24项：奖励、攻速、减伤、费用、红蓝金持续时间和倍率、追击范围及B常驻开关。**保存后完全退出游戏并重新启动**，返回标题或换图不应用新值。

菜单TXT `ProjectPBZ/Content/Paks/~mods/PBZSlitheringSword.txt` 中已有字段优先于MOD内 `config.json`。附带EXE配置工具修改备用JSON；已被TXT覆盖的字段需在菜单调整。首次安装器迁移有效旧JSON，升级保留玩家TXT原文。框架和其他MOD不随升级覆盖。

All 24 gameplay settings are read at startup. **Save, fully exit and relaunch.** Saved menu TXT fields override JSON. The optional Windows configuration app edits fallback JSON; use the in-game menu for fields already saved in TXT. The installer preserves existing settings and migrates valid old JSON on first setup.

## 兼容、卸载与验证 / Compatibility, uninstall & validation

- 参考环境：Steam AppID 4115450、build 26936481，PBZ专用UE4SS `v3.0.1-1195-g1ceefac8`。安装器按已验证的游戏EXE哈希检查；其他构建需单独确认。
- 与修改同一武器输入、技能、伤害、处决或动画的MOD可能冲突；未覆盖所有MOD组合。不读取或修改玩家存档。
- 退出游戏后可运行 `install.ps1 -Mode Rollback`，或按[卸载说明](docs/INSTALL.md)移走本MOD、菜单插件和三件动画；公共UE4SS、Mods Menu和其他MOD保留。
- [测试方法与证据边界](docs/TESTING.md)：离线契约验证状态机、边界和安装事务；不代表全部敌人、场景和组合已经实战验收。最新LT切入技与处决暂停衰减等真实战斗表现仍需覆盖测试。
- [隐私审查](docs/PRIVACY.md)：当前发行树清理开发证据和本机路径，旧Git历史按仓库所有者要求保留。

This release targets the stated Steam build and PBZ-specific UE4SS. Other game builds or overlapping gameplay mods need separate validation. It does not edit saves. Offline tests cover logic and file transactions, not every live combat scenario. See [testing](docs/TESTING.md), [privacy audit](docs/PRIVACY.md), and [asset notices](THIRD_PARTY_NOTICES.md).
