# 同原两系统任务：邮箱跨岗依赖补入
实际2026-12-03 05:21:41+08只读systemctl元数据及/proc原实例argv的path引用/存在性，未读任何配置内容、环境变量值或secret。已实读原邮箱05:15 RESULT，不唤醒邮箱、不重查1428/1441、不发送邮件、不新任务。

## B 任务调度中心：本岗可证的当前测试实例映射
- unit xuanjun-task-center-test，active，PID4058663；service身份xuanjun-task-center-test。
- 运行cwd=/opt/xuanjun-task-center-test/releases/1796044702-tc-claim-targets-f5a4284；current磁盘=/opt/xuanjun-task-center-test/releases/1796236890-tc-binding-verify-d3d5c69。不同版本分别保留，不能把d3当运行已加载。
- installed manifest ref=current/INSTALL_MANIFEST.json；04:59 hash bc7b15f10e9a38fce6872a22a9383d737d0d4ab6b55346d8085dbdcdea120a94；本轮未重复读取内容。
- 启动配置保护ref=/etc/systemd/system/xuanjun-task-center-test.service，dropins同目录.service.d/60-mcp-model-outbound.conf、80-mcp-observer-r2.conf、81-mcp-dispatch-existing.conf、82-formal-bootstrap.conf、83-native-sandbox-entry.conf、84-oauth-self-scope.conf。
- active argv实际引用的配置：/var/lib/xuanjun-task-center-test/v3/mcp-dispatch-existing.json（exists=true）；/var/lib/xuanjun-task-center-test/v3/real-window-20261127/mcp-development-config.json（exists=true）；test identity ref=/var/lib/xuanjun-task-center-test/v3/identities.json（exists=true）。这些分别是调度/开发/身份引用，**没有证据它们就是邮件transport配置**，不要让邮箱将任意存在的JSON作mailer配置。
- endpoint保护ref=/proc/4058663/cmdline的external-origin+base-path两字段，存在true；值未输出或另存，完整地址由原受控维护入口引用，不拿旧测试地址当正式。当前证实的是原test实例，不声称正式prod注册目标已映射。
- 合法只读面：既有维护carrier上的systemctl show指定元数据、原PID argv仅path项、文件stat/存在性/hash；不授权邮箱岗新增sudo或读取secret。公开投影200/事件口403沿用原回执，不能拿公开读回证明注册发信。
- 有据配置保管/安装责任：repair-installer01本席，原ed43移交，MIGRATION.md §5—6；完整会话agent:repair-installer:subagent:82b604dc-b843-4447-9f6b-905547839b70。必要受保护配置字段布尔由本岗沿原入口出，不让邮箱跨权。
- mail transporter_ref、隔离scope与应用注册→mailer实际绑定：UNKNOWN_NOT_READ。此处交给main的是本机非秘密实例定位，不是邮箱链通过。后续须同版注册发信绑定引用才能由原邮箱岗核布尔。

## A 任务中心管理后台：不可共用B的映射
- 独立当前unit/受控endpoint→实例→已装版本→mailer config保护ref：NOT_IDENTIFIED。原UI源码交接只证明候选，当前B树缺后台对应资源，不能把B unit/config复制到A或断言A没有部署。
- 旧Codex插件归A，但官方目录不返server binding/version/environment，不足以定位已装实例；不换URL/不装插件。
- 原UI交接来源agent:developer:subagent:644aed57-52d3-4b0d-8a6e-e71da23ce14a，workspace-developer/deliveries/admin-task-read-adapter-20261118/{HANDOFF.md,CONTINUATION_20261124.md}。这不是当前独立发布writer签收；现发布/配置保管岗位UNKNOWN，main沿现行移交表核，不猜人、不把开发作者或邮箱660接收岗冒配置owner。
- 合法只读面：现有上述代码/交接、官方插件目录；当前发布控制器入口尚无有据引用。缺件精确为A现行发布记录及保管岗位，不让邮箱重复历史安装准备。

## 协作结论
已将邮箱原03/1441保留为维护接口岗、installation660保留接收岗；均不等两系统发布配置owner。main可把B本机映射及A明确缺项回原邮箱链，先识别同版注册发信实际绑定，不发业务邮件。本轮无配置/权限/服务/注册/账号写；原主任务OPEN。模型openai/gpt-6.1-sol。
