# d3 邮件最小适配候选（原邮箱03）

<!-- project: path:/home/xuanjun_dev/.openclaw/workspace-developer -->
## 版本与范围
基线是 aa281 交付的 d3 磁盘叠加白名单源，不是活进程 f5，也不是纯 git 31c8bbc/2c901e2c 树。原 INSTALL_MANIFEST SHA=bc7b15f10e9a38fce6872a22a9383d737d0d4ab6b55346d8085dbdcdea120a94。原件和冻结包 pin 见 INTAKE/DELTA-MANIFEST。3005 是邮件 donor，不作为部署整树替换源。

只改部署 ops.factory：可选 mail_configuration 注入、原 install_mail、原 local_isolation/isolated_root；新增逐字原 community_mail_delivery 与薄 local_center(config) 工厂。部署 core/http/identity/backup/task_center_app 字节恒等；ops.copy_sqlite_snapshot、backup、runtime contexts 与其它既有函数 AST 恒等，见 evidence/preservation.json。工厂无 mail_configuration 时原业务行为保留；LOCAL_ONLY root/sink 来自同份配置，不自动回退 Hosted。

## 给 main → 原 c30f 的调用合同（不是已接入 B 的事实）
- 新接口：scripts.pr122_customer_mail_adapter.local_center(config) → 原 d3 Center；调用者负责 close center.db（PR122 App 本来逐请求关闭）。构建工厂 lambda: local_center(protected_config)。函数构建自身不注册账号、不 drain 旧 outbox。
- config 由既有可信配置岗交，不从 HTTP body 取得 keys/root/sink/身份。LOCAL_ONLY 严格 local_mail={mode,root,sink}；测试所用合成配置见 tests.setUp，不用真实保护配置。
- 原 PR122 HTTP/App 已支持 /customer/center/api/register、verify、login、me。本次测试直接执行未改的真实 Handler.execute（无监听），并读原库/sink，不模拟业务结果。
- B 活动 task_center_app.py 的 /api/session/login 是另一会话边界；/oauth/register 是 DCR，不是用户注册。B 路由/身份接线仍由原 c30f writer 基于其当前冻结版本决定；本岗未改其代码/工作树。需改承载候选是原 task_center_app.py 的路由组装/handler 或其既有上游代理配置，具体位置由原 writer 固定，不能凭本 d3 静态源认定活 B 同版。
- 最小对接方式是向原 PR122 App 注入上述 factory，保留其验证/登录/同源/可信来源/身份合同；本次不建立 TC↔PR122 token 映射或绕过现有身份；切勿把 PR122 登录成功当作 TC 会话已签发。
- 本候选没有正式 provider/测试收件 scope；Hosted 解析的 community_mini_host_config 延迟依赖仍待原82b受控交付，不用本地 sink 成功代正式投递。

## 安装准备（未执行安装、未授权现场动作）
1. 原维护岗核目标确为该 d3 baseline；校验 minimal.patch 各 before_sha256/全体保留项。f5 或任何其它叠加树不直接套包。
2. 在独占 staging 副本应用 minimal.patch（p1），加入原字节 native-repository/requirements-authority.lock；仅传 changed paths，不覆盖 core/http/identity/backup/TC。真实部署仍沿既有安装授权/唯一 writer。
3. 锁保持 cryptography==42.0.8；已用原 portable venv 42.0.8 跑定向4测通过，也以原46.0.3环境比较同4测通过，未安装/升级依赖。
4. CANDIDATE-INSTALL-MANIFEST 保留原全量条目并更新本次变化；未包含在200件源码白名单的原条目只继承原清单，非本轮逐字节观测。它是候选最终映射，不是已安装/加载清单或完整运行包。维护岗对完整目标核对后按原安装流程生成实装回执，不能拿 CUSTOMER_MANIFEST 替换。
5. c30f接线、原82b配置、安装与外部验收分别回证；本包只证明技术候选，不声称B注册已启用。

## 回退准备（未执行现场回退）
先保存目标原 ops、原安装清单/配置修订及数据恢复点；停用本次接线（归原writer），恢复原 ops，删除本次新增 mail_adapter/community_mail_delivery（仅原先不存在且本次引入的文件），恢复原清单；不要覆盖DB/WAL或撤回未知外效。现有core/identity/backup未改无需回退。独占技术测试仅清理 tempfile，无真实账号/邮件。

## 定向证据、实际链路与故障分支（PREFAIL）
测试入口 Handler.execute → ops factory / local_center → install_mail → 原 register → 本地 sink + mail_provider_attempts/outbox → 原 verify → login → session → 独立 SQL/read_local_sink。全程禁止 socket/SMTP/urlopen；网络/网关/实际B加载/Hosted外部层未测，不伪造HTTP已到现场。
- register未接线：HTTP503/VERIFICATION_CHANNEL_PENDING，ops注入/adapter为首定位；数据库错误：工厂/原Center.tx；本地sink失败：原 LocalMailSinkTransport；UNKNOWN：原MailDelivery/attempt表保留，不重投；verify失败：原Center.consume；登录失败：原Center.login；读回失败：原Center.session/SQL。
- 复用已有 attempt_id/message_key/audit；固定项目点位号未由父提供，登记待核，不自造任务号/运行拒绝。源码映射在 evidence/preservation.json 与 DELTA-MANIFEST，测试名绑定同一冻结源码；采集健康/现场日志链未实现不称已覆盖。
- 新4测覆盖真实HTTP注册→落本地metadata→验证→登录→session独立SQL读回、UNKNOWN不重投、隔离拒绝/原路径默认不变、copy_sqlite_snapshot保留。
- 只读核到原开发9.3、PREFAIL9.13及开发执行/审查续接两MD；原指定“两防回归MD”未给精确文件名，未以其它文件冒充签收。旧8+41未重跑。

## 备份
提交在原邮件 fix/pr122-local-mail-verify-20261130 分支，只有 deploy/pr122-customer-center/d3-mail-overlay/ 新目录，非改部署root源；交本轮增量 bundle，由原aa281沿已验证备份通道核远端。沙箱origin是原本地bundle；未核到邮件Github远端，不推到TC备份分支，不绕DNS/权限。备份成功以远端读回为准，本地commit/bundle不冒同步完成。
