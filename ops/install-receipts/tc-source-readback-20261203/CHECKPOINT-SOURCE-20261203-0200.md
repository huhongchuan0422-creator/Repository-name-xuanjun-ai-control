# 原安维01本人续接：2026-12-03 02:00检查点

## 签收与第一条工具实证
小维01本人沿原会话/原调度任务签收，不另开writer，不代developer改业务源码。02:00:41+08已实际执行date/readlink/systemctl show/两件sha256：
- current=/opt/xuanjun-task-center-test/releases/1796051422-tc-formal-port-4d9eba5；
- service active，PID4058663，ExecMainStartTimestamp仍2026-11-30 21:18:22；
- manifest c4881ad75f3e51295f192e105c44614091ef89098ed1462853a1c6f4a0f37c63；
- source842fe40d…、fixed entry284a6a84…与已签收安装回执相同。
02:02:25进一步逐件1636 file全hash匹配，mismatch0；原安装回执unit/dropins/development/dispatch config哈希全不变，carrier锁无holder；observer interval300。原两件源码确已装，direct app+test provider仍被选用，formal source selector=false。未重装/重启/切unit/身份/权限，不凭health200报验收。

## 这次重新核了真实来源，不沿用旧缺口推测
沿既有ed43保管范围只核三原目录顶层JSON登记，不递归备份/其它项目：
/var/lib/xuanjun-task-center-test/authority
/var/lib/xuanjun-task-center-test/v3/real-window-20261127
/var/lib/xuanjun-task-center-test/v3
19份schema级文档核验，credential/token/identities/keyring正文路径跳过（2份计数），无秘密输出；没有发现TC_HOST_PROVENANCE_CONFIG_V1配置，也无host_provenance_config_file/credential_custody_ref/host_credential_custody_ref登记目标。真实source候选0；不是全机不存在的断言。

原合法anchor精确ref：/var/lib/xuanjun-task-center-test/authority/owner_public_key.pem，存在true、与服务namespace同对象true。
原主体登记精确ref：/var/lib/xuanjun-task-center-test/v3/real-window-20261127/bindings.json；02:02:52真实无登录验签：原developer行anchor_matches=true、executor_identity_matches=true，但expired=true/currently_verified=false；另外两岗位均过期。未倒时钟放行、未续签、未重新handoff。
原受控producer精确ref：/var/lib/xuanjun-task-center-test/authority/grant_signer.py；当前SHA fd5c391a…654eb仍原五字段owner_grant实现，HOST_PRINCIPAL_BINDING_V1分支=false。没有旧正式source已恢复的证据。

## 唯一登记交付缺件/责任
缺的是**原task正式登录source登记件及其config_file保护ref/合法保管确认**；负责人就是原ed43信任根保管的安装维护岗位，由本席承接，不再泛称未知外部holder。
精确缺失字段：未登记的TC_HOST_PROVENANCE_CONFIG_V1顶层kind/tenant_id/task_id/trust_root_fingerprint/principals，principals[]的username/secret_sha256/role/binding尚无这份合法source件可引用；这些值不能由test identities、principal名字、owner_grant或代码样例填造。还需当前有效同scope的原signed developer binding，原bindings当前已过期。
config_file具体文件名/路径**未登记，UNKNOWN**；不为了给路径而捏造authority/source.json。本人合法凭据保管确认UNKNOWN_NO_CUSTODY_RECEIPT，不读出秘密，不重置，不向Owner索密码或全套资料。
原host attestation/项目隔离身份范围已授权，不能把producer缺能力说成原身份完全没批；但当前本轮只读令不授权扩大受限签名用途、生成凭据或切服务身份。源producer必要代码只交原developer c30f/f533原会话，不与其同写。

## 已核原装配入口和最短可执行交接
现装scripts/task_center_development_identity_entry.py已经有固定source+DevelopmentExecutorMapper→development_main调用，e21 db_path兼容在位；不缺完整formal selector/新域/新服务。
交接给原source登记/受控producer链的最小内容仅一件保护登记：config_file/ref＋当前有效原binding＋本人凭据合法保管布尔。保管岗按原受控入口恢复这件而不借私钥CLI；目前producer能力精确缺口已交前B检查点，开发原会话续办，本席不自行补业务功能。
一旦真实ref可用，本席可立即在不登录条件下构造HostProvenanceSource+受限mapper，输出验签/效期/唯一EXECUTOR匹配布尔。通过后实际加载须保持原unit所有无关argv，只改已批准身份entry与两个保护ref、去test selector；现无完整真实config_file，因此这一步NOT_RUN。任何实际服务变更先保存unit/current/config前像与DB一致保护、明确恢复边界，不在本轮擅自restart/Gateway变更。
再由原合法正式身份在同一原调度链执行签发/接收/结果回执与非作者独立读回；不重投旧FAILED、task/lease/队列，不让本席代业务身份claim。tools/list/task_claim_targets及业务闭环本轮均NOT_RUN；没有伪报HTTP首拒绝，真实首缺是source登记ref和有效绑定未取得，不是新HTTP401。

## 外效与证据限度
本轮只读代码/配置元数据/已有签名及哈希，没有打开DB、触WAL、请求网络业务API、签发、刷新OAuth、改队列或重驱业务。原旧FAILED外效继续保护；没有合法正式身份下的新业务结果对账，所以其最新业务终态UNKNOWN，不以源码/hash不变替代业务readback。
已过未变23测试复用；未重测。此前09:34 CHECKPOINT只获父指引，本席当前本地按确切文件名/历史搜索未独立定位全文，不捏造已实读；本轮独立现场实证以source-readback-20261203.json及binding-validity-20261203.json为准。
02:03:01 GitHub原candidate/tc-producer-ledger-merge-20261117 ref仍e84976239ab85830234c7031924dc41cb7ff7193。按该实际tip非强推追加本回执/安全核验器与证据，不动开发分支/WIP，不覆盖旧ops；实际新tip见GITHUB-SOURCE-20261203.json。
模型runtime=openai/gpt-6.1-sol。工具均终态；当前未提供sessions_send工具，按本原子任务completion回main，不借CLI/RPC替代通信。
