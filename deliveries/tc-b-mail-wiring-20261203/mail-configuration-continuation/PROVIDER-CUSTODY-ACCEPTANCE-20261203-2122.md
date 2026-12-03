# 原邮箱B provider配置保管职责：aa281本人签收

## 职责签收（新Owner决定supersede旧“找谁保管”断点）
Owner om_x100b7e22872b20a4cd1abaf95a6a0f3明确原邮箱B安装维护岗aa281承接本任务provider配置接件/保管/注入/轮换。本人签收，完整原会话agent:repair-installer:subagent:aa281589-1000-4dd1-9566-516a474b58c4；不新Agent/秘密系统，不把职责再转82b，不再向Owner问“谁保管”。
此前2113请求及21:18续办中的“实际provider保管岗身份未定”现在由此新指派解决，旧记录保留作历史；**新职责不等于已收到密钥、provider账号、授权测试邮箱或操作权限已迁移**。不读任何历史EACCES对象，不扩其它服务/生产权限。

本次先process list空；21:22:31+08原主机OpenClaw --help实际exit0，后续secrets/store/set/configure --help均exit0，仅help未写配置/secret。OpenClaw2026.9.9 bcfc888。官方文档已定点实读，未枚举team secret、未调用get、未读真实值。

## 最短现有官方masked接件入口
1. 原已认证Control UI **Settings → Secrets**，以kind=secret接件，并按已选provider设确切host限制。官方文档docs/cli/secrets.md:45–49说明该UI写现有team-scoped保护存储，secret输入不进入模型。
2. 同一原主机操作员TTY官方无回显输入：

    openclaw secrets store set EMAIL_B_TEST_TRANSPORT_SECRET --kind secret

这里只给非秘密项名，不在命令行--value或聊天传值；官方docs:75–79明确secret拒绝--value、TTY使用no-echo。SMTP或HTTP只选实际existing provider所需那一种材料，不收无关服务凭据。
3. 本席当前工具catalog没有官方secrets masked-prompt工具，不能假称已生成/送达一次性表单。主理人可沿上述**已核官方入口**协调录入，或交已有受控SecretRef引用；本席不架临时表单、不借CLI/RPC或数据库读绕write-only。

这里“可用”指本机已安装官方命令及官方UI功能合同已核；本轮未开启有人输入的会话、未收真实值，也不宣称网页表单已实际提交。
官方secret store是Gateway-wide/team-scoped（不是本任务独享Unix私库），secret get拒绝读值、列表仅metadata，不能把它改env以便模型/子进程取真值。不会为接件新开proxy/权限或修改全局设置。

## 一次需提供的最小项（仅安全引用，主理人沿官方秘密入口协调）
- **现有测试provider材料**：选定provider/已有账号与sender归属、HTTP或SMTP、原允许endpoint/额度scope的保护profile ref；HTTP API key或SMTP所需凭据通过上述masked入口接收，或直接给现有已授权SecretRef。不要在聊天给实际key、密码、地址或客户资料；不要求新开provider账号。
- **唯一授权测试收件人**：受保护测试邮箱ref及本次VERIFY一次发送＋收达/验证metadata读回scope、有效期/候选与实例适用性；Owner已允许真实发送，无需再确认同一发送许可，但不能凭空造收件人。
- **同版受信目标**：原B隔离实例、可信source_identity、de3+trusted_startup实际加载/原受控动作引用；如已有UNKNOWN发送，先提供原receipt合法对账面。

上述项可由原保护交付合并为一份metadata回执，不索秘密正文、不重复问保管岗位。82b只协作TC实例/非秘密配置映射，不替provider签权。

## 安全存入与应用消费分列，不冒SecretRef接通
现有应用原schema是version/endpoint_allowlist/bindings及每binding provider/account_id/transport/endpoint/quota_scope/from_address/secret_ref；原文件resolver识别secretref:///保护绝对路径，保护文档provider/account_id/readback。官方store的名称/opaque ref不自动等于这个file SecretRef。
若已有应用可消费的原保护ref，优先交该ref及授权resolver适用性；若新材料存官方secret store，由main沿现有官方配置/运行时支持面给**可被原受信caller合法消费的resolver/mapping ref**。未实际验证该映射前，分别记received与runtime_resolvable，不把store写成功当B可发信。
绝不调用secret store get/直接SQLite读/改成env/写自制exporter来绕保护。若现有官方运行时无法提供该消费合同，准确交原c30f该resolver消费点的最小支持delta，不新建秘密系统或代写第二业务实现。真实SecretRef解析/构造authenticate仅在材料、scope和合法入口齐后。

## 已有/尚未接收（本席事实）
已有：Owner保管职责授权、de3显式注入合同/5d664组合及19:36薄启动装配、原非秘密实例历史映射、官方masked存储入口文档/CLI。
尚未接收：实际existing provider profile、凭据或原可消费SecretRef、唯一批准测试收件scope/有效期、当前同版加载/可用动作及所需resolver映射回执。本轮未新建任何空secret条目或假ref，PROVIDER-INTAKE-CONTRACT.template.json只是无值接件合同。
原19:36/16:07代码和fake证据复用不再重跑，不冒真实发信/收达。技术LOCAL_ONLY状态保持，无live配置/身份/ACL/全局权限变化。

## 后续保管/注入/轮换责任（本席承担，不转岗）
接件通过官方保护入口完成后，本席仅记录名称/opaque ref、kind=secret、received布尔、受限provider/host/profile/用途、有效期和版本；不记真值。
合法配置/测试scope/同版caller及未知外效对账齐后，沿原可信启动注入(bindings,transports)，对唯一批准测试邮箱一笔真实VERIFY→独立实际到达/验证/登录状态metadata回读。码、凭据、正文仅保护层，成功才报实际验收；安装版本回读另列。
轮换使用原provider与保护存储的既有授权动作，记录旧/新非秘密revision、有效/撤销/恢复引用及适用scope；不猜造凭据或扩大权限，不删除历史证据/DB/WAL，不因轮换盲重发UNKNOWN。

本席无收到秘密则不启动真实authenticate/发送；当前这一步的最短动作是main沿官方masked入口协调上述一次最小材料接件，不再追“找谁”。原安装业务接收660保持，任务OPEN。原role/任务文档中的既有职责不改为全局系统权限；本次只作本任务非秘密签收/模板登记。
