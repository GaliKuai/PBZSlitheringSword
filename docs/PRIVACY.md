# 1.0.0 发行隐私审查

审查日期：2026-12-10。范围为本仓库当前跟踪文件、现有分支可达的历史对象，以及发行包中的文件。只记录类别和处理方式，不转载匹配到的个人路径或凭据正文。

- 初始远程为私有仓库，只有main分支，无Release。审查历史对象2587个。
- 当前4个文件含本机路径/用户目录：一份内部调查、录制清单、录制器安装脚本和录制器开关源码。当前发行树移除内部调查、实机证据、开发日志、录制器与私有构建参考图；开发库中的命名引用也另作便携化修订。
- 未检测到GitHub token、API key格式的真实密钥、私钥、私网IP或带签名下载链接。静态模式审查不能证明不存在任何形式的秘密；发布前继续对最终树和ZIP核验。
- 旧历史中7个文件对象有路径类匹配，没有检测到密钥/签名链接。**仓库所有者明确选择沿用原仓库公开，并接受已审查旧历史保留；没有重写历史或强推。旧路径仍可能在历史提交中读取，当前版本删除不等于历史擦除。**
- 当前发行包不含日志、存档、账号、机器关联配置、研究导出或临时下载URL。Git作者元数据与上述文件审查分别处理；新发行提交使用GitHub noreply邮箱。

## English

The current release tree excludes internal investigation notes, captured evidence, development logs, recorder tooling and the private build reference image. Four current files originally contained local machine/user paths; seven historical blobs matched path patterns. No token/private-key/signed-URL pattern was detected. The owner explicitly chose to make this existing repository public while retaining its reviewed history; no history rewrite or force push was performed. Old paths may remain visible in historical commits. Static pattern checks are a limited audit, not a guarantee against every possible secret format.
