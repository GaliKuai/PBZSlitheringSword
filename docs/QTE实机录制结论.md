# 灵蛇软剑QTE录制结论 · 2026-12-05

读取用户指定的「灵蛇软剑」目录下6段录制，共24文件；原始文件及逐文件SHA256已保存在本机 `workspaces/lingshe-qte-review-20261205`。仓库只保存结构化摘要及哈希，见 `evidence/qte-live-20261205.json`。

## 修复版实机结果

其中3段为1.3.1-qte，另3段为旧1.3.0-qte。新版3段全部正常关闭，16/16候选注册，12条导出事件，读取错误0、事件丢弃0、无日志截断，停止状态均为retained_inert。完整会话日志记录5次开始/停止，新版提供的目录覆盖第1、3、5次；不能把未提供的两次也当作已分析录制。

首次新版停止时间12:50:20.2239581，游戏日志持续到13:03:25.3978788，跨越785秒；期间包括后续战斗、普通处决和远程追击。最新转储仍为修复前12:33:48，此范围未再现旧崩溃。它证明本轮覆盖，不代表所有关卡和长期运行均已验证。

## 已确认入口

| 玩家动作 | 原生执行频道 | 类型及能力证据 |
|---|---|---|
| 半血破防后按提示使用铁狂拳套 | ShachiWeapon | CanPerformExecution=true；Execution.Type.Combat.ShachiWeapon.TieKuangQuanTao；PerformExecution=true；GA_TieKuangQuanTao_Execution_02 激活。此段来自旧版，未抓到能力结束。 |
| 远程红光后使用妙手飞刀追击 | ShachiWeapon | CanPerformExecution=true；Execution.Type.CombatFar.ShachiWeapon.MiaoShouFeiDao.Remote；PerformExecution=true；GA_MiaoShouFeiDao_Execution_Remote 激活并在约1.985秒后以cancelled=false结束。 |
| 普通处决 | Execution | 类型Execution.Type.Combat，PerformExecution=true，实际目标为华山敌人。不能把这条算成气劲流转追击消费。 |

两条武装追击共用 `ExecutionComponent:CanPerformExecution` 和 `ExecutionComponent:PerformExecution`，使用同一频道，通过ExecutionType选择具体武装与近/远程分支。武装执行基类K2激活与结束可以提供能力对象、施放次数和取消状态；当前只实证妙手飞刀的完整结束链。

## 尚未证明的部分与实现约束

- 通用QTE任务、Controller.ApplyQTE及Extension候选在这些录制中均未命中。不能因为它们已注册，就让势能重制依赖这套通用QTE任务；也不能据此断言它们在全部游戏中永远不调用。
- 新版不再Hook危险Widget中转。窗口反复出现与消失来自玩家对场景的命名，当前安全录制没有完整的窗口开始/超时事件。CanPerformExecution只在执行检查时触发，不是窗口显示时钟。
- CurrentExecutionInfo.Target可能残留上一轮执行目标；资格失败时仍看到旧目标，成功前也可能为空。后续必须从真实选中目标/执行事件确认当前追击对象，不能直接用此字段绑定当前QTE。
- CanPerform的当前去重仅按组件、阶段、频道与bool结果；相同bool下的类型/目标变化可能被抑制，因此不能从少量导出事件恢复完整窗口变化。
- 原生接受执行和能力激活不等于动作完整完成。扣费应匹配具体能力、玩家/世界和ActivationCount的非取消结束；铁狂拳套仍缺结束回调覆盖证据。
- Boss适用性、绕过原条件、不耗暗源、只允许兼容武学武装、目标无敌/超距取消，仍是MOD待实现及验证的规则。本轮没有修改这些行为。

这批数据已经提供可继续开发的原生追击入口，先不要求用户继续做同类泛录。下一步用已知执行频道和精确目标接口接入追击，补足窗口资格状态和结束覆盖，保持无对象/能力列表扫描。
