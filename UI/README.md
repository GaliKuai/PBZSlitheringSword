# 蓄势烟墨边框

Ink/frame00.png 至 frame15.png 由本次用户提供的透明烟墨参考图加工而来，
保留墨丝形状并制作周期位移、局部聚散。纹理RGB为白色，原墨迹作为Alpha，
运行时直接使用可调边框色，默认墨黑RGB 0/0/0；中心完全透明，不覆盖势能填充。

本地构建：`tools/build_ink_frames.py`，依赖Pillow和numpy。
原参考文件在 `tools/assets/ink-reference.png`，不随运行包复制。
素材来源仅确认是用户本次提供，未核实第三方公开分发许可。

16帧、2.4游戏秒循环；三段错相播放、邻帧插值。进入约0.22秒淡入、
退出约0.3秒淡出，持续期间透明度在55%至100%间柔和呼吸，均使用游戏时间。
帧由KismetRenderingLibrary.ImportFileAsTexture2D精确导入一次，
每帧分别存放于UMG Image.Brush，隐藏帧保留原生强引用。
没有游戏中解码动图、逐帧导入文件或创建控件。
导入失败会记录错误并回退静态空心框，主HUD继续工作。
