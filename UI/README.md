# 固定烟墨边框

frame00.png至frame15.png直接取自玩家最终选定的原2x3预设，字节保持。
外扩2倍（14参考像素）、源墨丝Alpha覆盖3倍，RGB为白色供固定墨黑染色，中心透明。
16帧、2.4游戏秒循环、三段错相、邻帧插值；0.22秒淡入、0.3秒淡出，55%～100%呼吸。
运行只在创建HUD时精确导入16张，Image.Brush持有原生纹理引用；无大小热换、暂存刷子或颜色文件读取。
导入失败保留主HUD并回退静态空心框。旧Presets与菜单均已撤下。

构建tools/build_ink_frames.py；校验tools/verify_ink_frames.py，依赖Pillow和numpy。
参考是本轮用户提供的透明墨迹图，构建源tools/assets/ink-reference.png不放运行包；第三方公开分发许可未核实。
