# 灵蛇软剑 · 势能重制 1.0.0

> 防守攒势，攻守随心。把一条势能，变成追击、快攻、切刀或一记重击。

这是《影之刃零》灵蛇软剑的玩法重制MOD。它将常驻架势、左右交替闪身、三格势能、影之武装追击与红蓝金三种转势整合起来，让防守积累的资源有更清楚的去处。

## 这一版能做什么

- **架势更顺手**：默认手柄B点按进入常驻架势，再按退出。可以走位，LB点按精防、RB手动交替闪身；原版长按防御进架势保留。
- **势能独立显示**：杀气条下方新增紫色三格条，每格100、总量300，跨格有音效提示。
- **防守获得势能**：精防、完美闪避默认各+25，完美应对红蓝光各+50，普通处决起手+50。同一次特殊判定不与基础奖励叠算。
- **超过一格就加速**：紫色势能严格超过100时，合格软剑攻击默认加速20%；不是正好100。
- **影武反击**：两格及以上，用「以柔克刚」触发完美防反，装备兼容影之武装后可按提示追击同一目标，消耗一格。原生起手前失败返还。
- **满格三选一**：满三格完美防反满足兼容条件后，可追击、按B接五连剑舞转红，或切刀转蓝。

## 红色 · 游若灵蛇

五连剑舞起手转红，剑舞起手至收招提供保护。合格软剑攻击基础速度默认×1.5，与被动乘算，势能超过100时合为×1.8；软剑重击杀气费用默认减免100%。收招后默认2秒接下一招，满条衰减默认12秒。

红色衰减时处决起手可补50。处决演出内暂停衰减，结束或取消后继续，不补扣演出时间，给连续战斗提供续航。**本版红色不开放转金。**

## 蓝色 · 绵里藏针

把灵蛇攒下的势能交给切入武器，默认生命伤害和敌方杀气伤害各+50%，切手技同样享受。切手技结束后默认2秒接招，首个合格攻击起手后开始消耗，满条默认12秒。再次切刀取消蓝色。

## 金色 · 势大力沉

蓝色满三格且尚未启动衰减时，按住防御默认0.6秒蓄满，**松开后生效**。默认最多保留10秒，合格伤害×3；确认有效伤害后扣一格，最多三次结算。扣格后0.3秒内的后续多段命中继续吃增伤且不重复扣格，最后一格同样适用。剩余金色可以带着切刀。

## LT捷径与原生追击

灵蛇LT绝技实际成功起手后直接补满紫条。绝技期间B接剑舞转红，切刀转蓝；正常结束后默认再留1秒选择时间。失败起手不补满，此捷径不额外开放影武追击。

影之武装按各自原生气劲流转判定，兼容有对应追击的近战和远程武装，优先当前槽，再尝试另一槽。妙手飞刀按目标类别选择追击；血滴子、游龙叉、虎炮使用指定原生段，不接入血滴子与游龙叉的特殊处决。接受MOD追击输入后有0.3游戏秒暗源费用保护，随后恢复正常费用。

## 游戏内配置

设置 → Mods Menu → **灵蛇软剑 · 玩法配置（重启生效）**。24项包含势能奖励、攻速、减伤、费用、红蓝金倍率和持续时间、追击距离及B常驻开关。

**修改并保存后，完全退出游戏再重新启动。** 菜单保存的TXT字段优先于备用JSON，附带配置工具只修改备用JSON；升级保留已有玩家设置。

## 安装与前置

1. 安装匹配游戏的PBZ专用UE4SS，确认包含shared/UEHelpers。
2. 安装官方Mods Menu 1.3.0或更新版本。安装器锁定的下载参考为1.5.0；框架作者不允许转载，因此本包不包含框架或hid.dll。
3. 退出游戏后，通过原管理器更新唯一条目，或按包内说明合并platform与ProjectPBZ到游戏根目录。升级保留旧JSON和TXT。
4. 重启游戏，装备灵蛇软剑。需要自动安装可把GitHub仓库地址交给Agent，按AGENTS.md执行检查、校验、备份和部署。

官方菜单：https://www.nexusmods.com/phantombladezero/mods/149
源码、最新版和Agent安装：https://github.com/GaliKuai/PBZSlitheringSword

## 兼容与反馈

参考Steam AppID4115450、build26936481及PBZ专用UE4SS v3.0.1-1195-g1ceefac8。不同构建、重叠的武器技能/动画/处决MOD和其他组合需要单独验证。本MOD不编辑存档。

离线测试验证了状态机、输入/费用边界、配置和安装事务；不等于全部敌人、关卡与MOD组合实战通过。反馈时提供游戏构建、版本、复现步骤和必要日志，去掉本机路径、账号与密钥。卸载只移走本MOD、独立插件及三件闪身动画，保留共享前置。

---

# English · Slithering Sword — Momentum Rework 1.0.0

> Defend to build momentum. Spend it on a follow-up, faster attacks, a weapon switch, or a heavy burst.

A gameplay rework for the Slithering Sword in Phantom Blade Zero. It connects a toggleable stance, alternating manual sidesteps, a three-segment meter, Phantom Edge follow-ups and red / blue / gold states into one combat loop.

## Main features

- **Toggle stance:** tap B to enter or leave a persistent stance. Movement remains available; tap LB for precise defense and RB for an alternating sidestep. Native hold-to-defend remains supported.
- **A dedicated meter:** three 100-point segments below the stamina bar, with an audio cue whenever a segment fills.
- **Rewards for defense:** precise defense and perfect dodges grant 25; perfect red / blue responses grant 50; a normal execution started with the sword restores 50. Special and basic rewards do not double-count the same event.
- **Passive speed:** eligible sword attacks gain 20% speed strictly above 100 momentum. Exactly 100 does not qualify.
- **Native follow-ups:** at two or more segments, a perfect native counter can offer a compatible equipped Phantom Edge follow-up on the same target. It spends 100, refunded if native startup fails.
- **Full-meter choice:** a qualifying perfect counter at three segments offers a follow-up, B for the five-hit dance into red, or a weapon switch into blue.

## Red — Flowing Serpent

The five-hit dance turns the meter red and provides protection through its recovery. Eligible sword attacks use a ×1.5 base speed multiplier. With the passive bonus above 100, this becomes ×1.8. Native sword heavy-attack stamina cost is reduced by 100% by default. The post-dance activation window is 2 seconds; a full meter drains over 12 seconds after activation.

Executions restore 50 and pause red drain throughout their animation, resuming afterward without charging for the paused time. **Red-to-gold is disabled in this release.**

## Blue — Hidden Needle

Transfer the meter to the switched-in main weapon. Its health and enemy-stamina damage gain +50%, including the switch-in attack. That attack does not start the drain. The next eligible attack activates it within a 2-second window; a full meter lasts 12 seconds. Switching weapons again cancels blue.

## Gold — Crushing Force

With three full blue segments still pending activation, hold defense for 0.6 seconds and **release at full charge**. Gold lasts up to 10 seconds and multiplies eligible damage by 3. A confirmed damage group spends one segment, for up to three spends. Further hits within 0.3 seconds share the bonus without another spend, including the final segment. Remaining gold survives weapon switching.

## LT shortcut and Phantom Edge support

A successful native Slithering Sword LT startup fills purple and offers red / blue selection. Press B for the dance, or switch into blue. The choice remains during the ultimate and for 1 second after a normal end. Failed startups grant nothing; LT does not independently offer a follow-up.

Compatibility follows native follow-up data for both melee and ranged Phantom Edges. The current slot has priority, then the other slot. Target-specific native segments are used where applicable; special executions for the Blood Dripper and Dragon Fork are excluded. The accepted MOD follow-up input has a 0.3-game-second resource-protection window, after which normal costs resume.

## Settings, installation and compatibility

Open Settings → Mods Menu → the Slithering Sword gameplay entry. Its 24 settings cover rewards, speed, damage, costs, durations, range and the B toggle. **Save, fully exit and relaunch the game.** Saved menu TXT fields override fallback JSON. Existing player settings are preserved during upgrades.

Install the matching PBZ-specific UE4SS with shared UEHelpers, plus official Mods Menu 1.3.0 or later. The installer's pinned official menu reference is 1.5.0. Mods Menu and hid.dll are not bundled. With the game closed, update your original manager entry or merge the release's platform and ProjectPBZ folders as instructed, preserving existing settings. AI agents can follow AGENTS.md for verified downloads, backup, install and rollback.

Official menu: https://www.nexusmods.com/phantombladezero/mods/149
Source, latest release and agent installer: https://github.com/GaliKuai/PBZSlitheringSword

Reference environment: Steam AppID4115450 / build26936481 and PBZ UE4SS v3.0.1-1195-g1ceefac8. Other builds and overlapping weapon, animation or execution mods need separate testing. This MOD does not edit saves. Offline checks validate logic and installation transactions, not every live encounter or MOD combination. Remove personal paths and credentials from bug reports. Uninstall only this MOD, its plugin and three animation files; retain shared prerequisites.
