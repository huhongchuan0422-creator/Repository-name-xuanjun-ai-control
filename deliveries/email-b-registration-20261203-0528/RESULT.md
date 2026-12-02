# B任务调度中心：新映射后实际隔离注册边界检查

开始2026-12-03 05:28:31 Asia/Shanghai，首动作本人读取EMAIL-DEPLOYMENT-MAP-20261203-0521.md；后续普通uid只读实际release源码并做本岗目录隔离技术检查。无后台、未安装/改业务源码/读保护配置/发真实邮件。A管理后台不使用B映射，仍独立缺现行发布映射。

## 实例与版本（不混报）
82b原映射：unit xuanjun-task-center-test；运行引用f5a4284（release 1796044702-tc-claim-targets-f5a4284）；current磁盘d3d5c69（1796236890-tc-binding-verify-d3d5c69）。本席未宣称d3已运行或正式production。
本轮两树task_center_app.py实际SHA均26bd2fa6d8cdd76945a61f95acebf127b0562d68fdfa7d20341a6cfd39bfb043；其pr122_customer_core SHA均c27354f5c288a58f275411653ee7295937c256745f5d036f141f6dd87f764c39，与3005候选d51ca10c…不同。两树scripts/community_mail_delivery.py存在性见VERSION-COMPARISON.json，不能用3005测试冒B同版实装。
实际task_center_app路由：/api/session/login；/oauth/register→mcp_auth_store.register(value)，DCR_REGISTER OAuth客户端登记，不是用户邮箱注册；其FileTestIdentityProvider只校验既有fixture身份。不在该handler找到用户/api/register字面入口或mail导入，此范围不足外推所有代理/适配层不存在。

## 已执行：B运行引用源码的隔离边界
05:29:43–44，载入f5 release的原Center，独占新技术目录、临时合成key、mail_ready默认false，不读现场DB/身份配置。
调用一次原register，真实首错VERIFICATION_CHANNEL_PENDING；账号0、outbox0、网络尝试0。证据B-running-source.json。
这证明该源码在未绑定mail配置时的边界，**不是对活服务发过注册请求，也不是证明live mail_ready=false**。现场protected config布尔仍由82b提供。

## 已执行：3005候选真实factory注册→合成收件（不是status代验）
05:30:59–05:31:00，原factory + 原local_sink_configuration，调用一次register，未调用local-mail-status、local-mail-drain或verify组合，也未monkeypatch邮件transport。只有防网络guard，捕获到网络尝试=0。
- register返回CHECK_VERIFICATION_CHANNEL。
- 技术隔离合成账号1（非正式账号）、verified=false。
- outbox1、provider attempt1；mail_receipt=ACCEPTED/LOCAL_SINK_PERSISTED。
- 合成sink metadata1条，network_delivery=false。
- 验证前login真实返回INVALID_CREDENTIALS，未建立会话。
- 未读取token、未消费验证链接；正向verify/login/session验收NOT_RUN，不能把拒绝登录当登录通过。
05:31:25用独立新进程调用原local-mail-readback（去掉keys/providers的只读config），exit0，records1，ACCEPTED/LOCAL_SINK_PERSISTED、outbox ACCEPTED、无地址/token/password/body字段，见INDEPENDENT-READBACK.json。
这是候选注册到mailer真实本地持久化证明，不是B运行实例集成通过、不是Hosted/真实邮件收达。旧远端effect UNKNOWN未重发/换键；新技术合成目录保留DB/WAL/证据、不删除。

## 实际依赖首错与恢复
候选首次import使用既有delta-env/site时，宿主glibc2.32与缓存2_34 crypto库不兼容，ImportError GLIBC_2.33 not found；发生在应用创建前，技术candidate目录空，经核对后才同号续跑，无未知业务effect。
复用缓存同版本cryptography46.0.3 manylinux2_28 + cffi2.0.0 + pycparser2.23到本目录libs；cffi/pycparser匹配已有manifest pin，三wheel RECORD全部核验。2_28 crypto为缓存兼容构建，其外层SHA记录DEPENDENCY-TECHNICAL.json，不冒原production runtime固定2_34 wheel。无pip/下载/全局依赖升级；仅技术隔离用，不当正式runtime安装。

## 第一现场集成缺口与82b精确只读投影单
已有B实例映射后不再报告“无B部署入口”。现缺：**B实际会话/用户身份入口与3005邮件注册适配器的同版接线实证**。不是邮箱模块再写一遍，也不把OAuth DCR当账号注册。
保护配置保管/安装责任已由新原件具名证明：repair-installer01原82b，完整session agent:repair-installer:subagent:82b604dc-b843-4447-9f6b-905547839b70。原配置ref见EMAIL-DEPLOYMENT-MAP-20261203-0521.md：unit/dropins、argv引用mcp-dispatch-existing.json、mcp-development-config.json、identities.json；这些不是已证mailer配置。
请父桥沿82b原会话只回布尔（不要保护值）：
1. live身份provider是fixture还是支持本次邮箱用户注册的适配器？user_registration_to_mailer_bound、bound_to_running_source_identity；不要输出用户/tenant/key。
2. mail_transporter_ref_present、protected_config_exists、runtime_config_binding_matches、provider_available（仅可由无外发只读面取到时）；不存在或不可读分别false/UNKNOWN，不调用authenticate试探。
3. isolated_scope_exists/applicable、approved_test_recipient_ref_present、single_registration_send_permission_present。
4. 若有用户注册真实受控入口，只回可由本岗合法调用的非秘密入口ref及同版/授权范围；测试收件身份保护引用仍不进聊天。
本席未跨权读这些文件、未更改sudo/ACL/身份或服务。本轮当前工具未提供sessions_send，投影单随父桥回执交，不声称已送达82b。

## 未测
B活HTTP注册/真实送达/链接验证/正向登录/正式账号读回均NOT_RUN；实际保护transporter/isolation布尔UNKNOWN待82b；A仍映射缺件。当前只新增可执行技术证据，不宣称正式验收。
