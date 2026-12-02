# Owner06:25：3005 adapter与B部署f5/d3静态差量

首工具2026-12-03T06:26:48+08:00，exit0；后续两次静态比较均exit0。本轮结束，无运行/queued后台；没有执行任何注册/验证/登录测试，没有写release/config/服务、发信、账号或权限。06:09已通过技术全链原证据email-bound-fullchain-20261203-0608/TRACE.json直接复用。

## 比较固定范围
3005ca82052165c250ce081a55f26b01cbbf73cc用既有隔离source副本；f5/d3仅按82b既有release引用普通权限读取静态源码/INSTALL_MANIFEST，不声称是本轮重新核活PID。未读保护配置。所有摘要在STATIC-COMPARISON.json，函数差量与清单在SEMANTIC-AND-MANIFEST.json，依赖/字段在DEPENDENCY-AND-CONFIG.json。

## 路由与注入点
- 三树PR122 HTTP模块都有/customer/center/api/register→center.register契约；不需要另造注册业务逻辑。
- B实际task_center_app.py另走/api/session/login，/oauth/register是DCR；未见它调用PR122 center.register/mail_configuration。PR122模块文件存在≠已装进B活动handler。外层身份注入/代理同版映射仍不能凭源文件存在推断，保护配置交82b投影。
- f5/d3 ops.factory(config)不接受mail_configuration；3005 factory(config,*,mail_configuration=None)可调用原install_mail。3005独占隔离源来自local_mail{mode,root,sink}，不是SMTP密码开关。
- f5/d3缺scripts/community_mail_delivery.py；3005该文件SHA 68de17577c540dc5072df4e58708badfc9f7173c5f06b60cf8b8c920e9005de1。f5/d3 ops SHA d4695109…；3005 ops993a8212…。

## 可确定的最小需装范围（下界，不是现成可执行安装包）
1. 新增原scripts/community_mail_delivery.py（复用现成注册/mail_receipt/local sink；不写第二邮件系统）。
2. 对**部署基线**scripts/pr122_customer_ops.py作定点合并：mail_configuration注入/install_mail、LOCAL_ONLY独占root/sink解析、配置绑定入口。只移必要片段，不整文件覆盖。
3. B真实注册/身份调用入口接到上述已有factory/adapter的同版接线delta及路由映射：具体承载文件必须按原部署writer现行调用图冻结，不能本席猜改task_center_app.py或绕其身份合同。
4. 隔离配置/模板：deployment_profile、local_mail严格{mode,root,sink}，以及原keys/active_key/providers的合成shape。真正注入为factory(...,mail_configuration=local_sink_configuration(local_mail.sink))。本岗现有技术配置位于email-bound-fullchain-20261203-0608/isolated/local.json，uid1002/0600；不复制其生成值至现场。正式受控位置与caller/target绑定由82b原入口保管，未授权从此技术配置推为live配置。
5. 配套重建部署同版INSTALL_MANIFEST（原清单基线/差量/最终文件SHA）与源码/制品pin，不把3005 REVIEW_ONLY CUSTOMER_MANIFEST直接盖安装manifest。必要定向测试/验收材料由原代码交付链随该delta提供，本轮不跑。

## 明确不能盲装的文件
- f5/d3 ops另有copy_sqlite_snapshot，候选没有；backup/main/runtime context有差异。整覆盖将退掉部署既有实现。
- core SHA部署c27354f5…、候选d51ca10c…；__init__/encrypt/decrypt/challenge/binding_challenge/revoke均有语义差异。不是简单缺邮件模块，不得降级覆盖核心。
- HTTP SHA部署72822ce8…、候选6b252f8b…，execute/handler/serve等不同；不整覆盖。
- identity部署c78833fb…、候选5b2ac934…不同。安装邮件模块对原identity API的兼容点需由原开发在部署基线合并确认，不把候选identity全替换。
- profile/providers/evidence/privacy四件逐字节相同，直接复用，不加入“需重装”名单。
- community_mini_host_config.py在部署指定位置缺失，但它是邮件模块真实Hosted SecretRef解析的延迟依赖；LOCAL_ONLY构造不经过该resolver。不得为本次本地sink强行部署Hosted配置读取链；未来启用Hosted时该依赖及保护合同另列实际缺项。
- runtime/package builder在部署指定脚本位置不存在，并不证明B运行依赖缺失，不能据此安装整栈。

## Manifest与依赖摘要
f5 INSTALL_MANIFEST SHA 2b0ca59c3dca971930eaf8a116e7a2bc456723448d68091a28d8286ece13a0f0；d3 SHA bc7b15f10e9a38fce6872a22a9383d737d0d4ab6b55346d8085dbdcdea120a94。两者base_commit=2c901e2ce7d8efd3d39f24c7ff3baf303cdfe87b，parent_commit=3df3fc40d4cadaa51276dd9d5e6f59372bd2ddaa；是含叠加的安装清单，不将base当活进程source_commit。
3005 tar CUSTOMER_MANIFEST SHA725de8684669ad003d7647662344622d7a060ef81228330b29e56e39e6f424ca，声明Python>=3.11/cryptography46.0.3；原runtime WHEELS固定crypto46.0.3 manylinux2_34、cffi2.0.0、pycparser2.23，全文SHA在JSON。
本轮B安装manifest可见producer-test-assets/deps等依赖资产引用，但不能据此认定活动解释器/PYTHONPATH在消费它。06:09技术链实际用相同版本缓存crypto2_28兼容构建（DEPENDENCY-TECHNICAL.json），不冒production2_34依赖同版实装。
保护运行环境若需核，只请82b白名单给Python/crypto/cffi/pycparser版本及实际依赖manifest/hash/路径引用布尔，不读env值、不全盘扫、不整栈升级。

## 第一缺件及责任
**首缺不是再次找配置密码，而是原代码交付链基于当前部署叠加基线、保留core/identity/backup增强并把B实际注册/身份入口接到现成3005 mail adapter的冻结同版最小delta+完整安装manifest。** 当前3005是另一闭包，不能把“新增邮件模块+配置”说成足够安全可安装。
业务源码/必要适配与同版制品交原developer邮箱03 bb5d经父桥续，不另开writer、不另写业务。82b保管B实际发布/保护配置与白名单运行依赖映射；本席原邮箱03负责上述差量安装维护准备，installation660接收保留。
本轮无不可读/权限拒绝，无跨权。冻结delta未交前仅输出最小范围/保留项，不安装、不把静态比较或既有技术PASS当B正式注册验收。
