# 原邮箱03：同版隔离mailer绑定及注册→验证→登录闭环

首工具2026-12-03 06:08:40 Asia/Shanghai；06:09:35–36完成一次完整新技术链，06:10:03独立进程只读复核。无后台进程。

## 实际测试身份与边界
测试commit固定3005ca82052165c250ce081a55f26b01cbbf73cc，从git archive复制到本目录source，SOURCE_COMMIT及三模块implementation_sha256记BINDING-DIFF.json。原源码tracked/index未改，既有__pycache__保留；未写业务delta。
原82b的B运行引用f5/磁盘d3仍独立记录，不称其为3005，不对live B安装/注入配置。A后台不借B身份。
使用05:28已验证的同版本隔离libs；不pip、不升级/下载、无全局runtime变更。新测试仅为新增授权完整验证/登录闭环，不复跑已过8+41或旧sink单项，也不重跑未绑定失败用例。

## 最小绑定：字段/来源/保管，不输出值
实际本岗可写配置：本目录isolated/local.json，uid1002/0600；父isolated目录0700。此为Owner本轮获准技术副本配置，不是现网受控配置。
字段：local_mail严格{mode,root,sink}，mode为LOCAL_ONLY，root/sink为该独占技术目录；deployment_profile复用OFFICIAL_LOGIN_ONLY_V1；keys/active_key为程序生成合成加密材料，仅保存在私有配置；providers来自原模板的合成shape，不引用真实SMTP身份。
真正启用mailer的差量不是手改mail_ready、伪造provider或新写transport，而是原接口：
  mail_configuration=community_mail_delivery.local_sink_configuration(config.local_mail.sink)
  center=pr122_customer_ops.factory(config, mail_configuration=mail_configuration)
该原factory调用原install_mail，mail_ready读回true。绑定diff字段及各自来源详BINDING-DIFF.json。维护保管责任为本席repair-installer原邮箱03，仅限本技术副本；B正式保护配置责任仍82b原映射，不越权写。

## 一次完整链逐步实证
1. 注册：原center.register一次，CHECK_VERIFICATION_CHANNEL；账号1、未验证；outbox1、provider attempt1，mail_receipt ACCEPTED/LOCAL_SINK_PERSISTED。
2. 验证：仅程序内部从本次合成加密outbox取得验证值，调用原center.verify一次；verified=true、verify challenge used=1。无验证码/token值进入stdout、trace、模型或Git。
3. 登录：原center.login及原center.session(token,csrf)实际成功，session_authenticated=true、csrf_valid=true、同一注册账号；不输出会话token/CSRF。
4. 账号读回：账号1、verified=true、激活epoch已增加、session1。
5. 关闭原Center后，以原metadata readback接口读取本地sink，records1、ACCEPTED/LOCAL_SINK_PERSISTED。
6. 独立新进程重新读取已落盘配置的schema/metadata，并以mode=ro读取本次技术DB：accounts1/verified1/session1/used challenge1/attempt1；原独立邮件metadata读回records1。见INDEPENDENT-READBACK.json。

原业务源码/transport/verify/login实现均未monkeypatch；只有网络禁止guard。network_attempts=0，network_delivery=false，无客户数据/真实邮箱/生产凭据。没有正式账号；仅本次隔离合成账号。没有first_failure，技术闭环实际通过，非作者自批独立验收。

## 严格未完成项
这是3005技术副本中调用原函数的完整闭环，不是B活HTTP注册、外部验证链接点击、Hosted真实送达或正式账号交付。合成验证值从本次本地加密outbox在程序内部取得，不冒经真实邮箱收信；本地sink仅持久metadata不含邮件正文。
B live用户注册入口→同版mailer适配器的受控绑定/保护配置布尔仍需82b原入口证实；本轮无现场配置/权限/服务/身份变更，不能从本技术PASS推导live已接通。旧远端UNKNOWN effect保持、零重发，不删除原DB/WAL或旧证据。
本次所有技术目录/配置/DB/WAL保留，含合成材料的config/DB不进入GitHub；仅脱敏diff/trace/测试脚本/回执可备份。
执行模型runtime声明openai/gpt-6.1-sol，未独立session_status核验。
