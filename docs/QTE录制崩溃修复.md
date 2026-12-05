# QTE录制崩溃 · 2026-12-05

用户在半血破防等待QTE消失时崩溃。已保存原转储、UE4SS日志、安装脚本和三段近期录制；原始内存转储只留在本机workspaces/pbz-qte-crash-20261205-123348，不随仓库或修复包分发。

Windows DbgEng定位到PBZ+0x61b4360读取空地址，FFrame的Code为空；UE4SS原生包装器间接调用储存的原脚本入口。崩溃发生在停止录制约77秒后。只有导出符号，RemoveCallback+偏移等显示名不能当作精确函数边界。小转储未包含FName池，不能确认具体UFunction名称，也不能断言延迟解绑是唯一根因。

另外已经实证旧候选的分类错误：日志中OnExecutionWidgetShown与NS_QTE_Fail_Event注册为native，旧代码却按script标注。原生空脚本中转入口不可仅靠Lua pcall保证安全。

修复候选1.3.1-qte：移除全部Widget中转钩子和未加载QTE动作候选，保留16项；按精确UFunction实际Native标志选回调；QTE Hook进程内只注册一次，停止仅撤去活动会话引用，不调用UnregisterHook，再录复用回调；修复false返回值在unwrap中被错误回退成包装对象。

旧weapons/load/batch回归通过。QTE两会话测试通过，验证不重复注册、不解绑、迟到回调空闲不读参数、false保持为false、阶段和TSV输出正确。这些不等于原场景战斗验收。

修复包已构建，CRC通过；安装暂被仍运行的UE MM阻挡。其完整路径经QueryFullProcessImageNameW核对，正常关闭请求后进程仍在，Stop-Process拒绝访问。已请用户完全退出管理器；尚未宣称安装成功。

此前成功追击录制有效：ShachiWeapon频道资格返回true、类型Execution.Type.Combat.ShachiWeapon.TieKuangQuanTao、PerformExecution返回true，随后激活GA_TieKuangQuanTao_Execution_02。旧Shown事件应按实际native前置解读，原记录不修改。

## 用户退出UE MM后实际部署

2026-12-05 12:47，用户确认退出管理器，重新核对两个进程均未运行后完成安装。11个安装文件与源码逐字节一致，用户热键和模式文件哈希未变，60个既有录制文件哈希未变。通过Steam启动，新主进程PID4100；12:47:25.1198342日志确认为1.3.1-qte、Mode=qte、OEM_FOUR/OEM_SIX。启动时未见新转储；原战斗场景与停止后至少90秒观察仍待用户复测。备份backups/hook-qte-fix-20261205-124704。

## 用户录制复核

用户提交六段，含1.3.1新版三段，均16/16注册、0读取错误、无截断、停止保留空闲绑定。完整会话首次新版停止后继续运行785秒，未见新增转储，本轮未再现旧崩溃。完整结论及剩余覆盖限制见QTE实机录制结论.md；不能把本轮通过推广为所有场景不崩溃。
