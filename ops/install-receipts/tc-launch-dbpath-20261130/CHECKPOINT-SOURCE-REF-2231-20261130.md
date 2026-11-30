# 原430/c30f：source/mapper原交接定点追溯

## 本轮新结论（22:32:33+08现场）
不重装/重启/重测，current磁盘e21、direct app PID4058663保持；没有激活development_main。网络/DB/业务调用0，未读出任何密码、摘要、token、签名或主体标识值。

**不是“现成SSO只差路径”，也不是缺完整formal selector。** 找到原SOURCE-CUSTODY-TRACE-1313及SIGNER-PURPOSE-READBACK的具名职责依据：原信任根/签发保管岗为“小维ed43”安装维护岗位，现由本原安维链承接；服务身份xuanjun-task-center-test，保护域/var/lib/xuanjun-task-center-test/authority/。不是未知外部平台/自然人，也不能让Owner寻找不存在的账号。具体授权用途和受控接口限制仍原样保留，不因职责继承自动扩签。

## 精确缺交付的一件
**原task正式developer登录source登记件及其保护ref/保管回执**，由上述原TC信任根保管岗沿原受控producer交付；不是test identities，不是claim custody，也不是owner_grant。
字段位置（只列schema，值不出保护存储）：
- TC_HOST_PROVENANCE_CONFIG_V1顶层：kind,tenant_id,task_id,trust_root_fingerprint,principals。
- principals[]：username,secret_sha256,role,binding。本人现有凭据合法持有确认另给布尔，不生成/重置/复制fixture。
- binding：原同task HOST_PRINCIPAL_BINDING_V1 signed developer身份，原根、主体、tenant/principal/task匹配及当前有效期；不拿旧owner_grant重解释。
- 对外仅交config_file绝对保护引用、hash/owner/mode、对应原source版本和验签/未过期/唯一EXECUTOR匹配/本人保管确认布尔。当前config_file具体路径**未交付，UNKNOWN，不填假名**。

可复用已核anchor：mcp-development-config.json.claim_registration.owner_public_key_file → /var/lib/xuanjun-task-center-test/authority/owner_public_key.pem，存在true，与服务root同对象true。
当前登记六件：mcp-development-config、bindings、caller、decision、registration_custody、writer_context均存在且same_service_object=true，但is_formal_source=false；其顶层host_provenance_config_file/credential_custody_ref/host_credential_custody_ref全false。当前argv两个formal source/anchor selector均false。只限这些原登记和交接范围，不重复全机扫描。
原grant_signer.py现SHA fd5c391ab2b3702ab7e0a187244ac1d4b57a700799314f6839fefb1ad60654eb，与保管记录同；仅接受issuer/subject/developer/contract_sha256/valid_until五字段，支持HOST_PRINCIPAL_BINDING_V1=false。没有现成纯主体登记/续期接口可直接执行；不能改名载荷、读私钥绕过或重跑stateful handoff。原host attestation授权存在，不重批既有根托管；将其用于本人登录登记的已部署受限用途/producer能力缺口仍须父按原授权原文核定，不能把技术可签当许可。

## 纠正ASSEMBLY-2129的最短方案细节
先前建议直接HostPrincipalMapper虽能构造原guarded链，但对本人OAuth路径**不完整**：该mapper保留signed role=developer，而原OAuth本人分支用TASK_EXECUTOR。现装DevelopmentExecutorMapper=false、task_center_development_identity_entry.py=false。这两项的必要接线已经原开发候选1b6ccf19实现，不必另写source/新issuer。
原候选路径：workspace-developer/deliveries/tc-formal-identity-entry-20261128/；REPORT-1b6ccf1.md、SOURCE-CUSTODY-TRACE-1313.md、pinned/scripts/task_center_development_identity_entry.py已实读。
该固定entry真实调用：
1. argparse取--anchor-public-key-file / --host-provenance-config-file。
2. HostProvenanceSource(anchor_ref,config_ref)。
3. 读取原--mcp-development-config-file，仅以DevelopmentHost(config.bindings)复用绑定。
4. DevelopmentExecutorMapper(source,bindings)：signed developer + tenant/principal/task +唯一EXECUTOR精确匹配，映射TASK_EXECUTOR，不给admin。
5. development_main(app_argv,issuer=SOURCE_REF,provenance_source=source,principal_mapper=mapper)，SOURCE_REF固定project-trust-root，不需要猜issuer新值。
6. e21 launch现已具db_path=args.db=true；正式session/OAuth沿原canonical，原native_sandbox构造，不开模型worker。

旧候选基于2c901e2，**不能把它的launch/整树覆盖e21**；候选仅2runtime必要差异（provenance_source追加受限mapper、新增fixed entry）需原小开01父桥对当前e21/1c42a2db代码面定点合并交同版制品。旧14测试只证明原候选，不冒本轮新版本验证。本席未修改任何源码或叠装它。

## 最短激活参数/合法服务入口（方案，未执行）
原同一xuanjun-task-center-test unit原受控carrier维护入口；原Python解释器不变，启动脚本从task_center_app.py换为task_center_development_identity_entry.py；加：
--anchor-public-key-file /var/lib/xuanjun-task-center-test/authority/owner_public_key.pem
--host-provenance-config-file <由原保管岗实际交付的config_file引用>
原app argv保持db/tenant/principal/host/port/external-origin/base-path/authority-key/model-key/development-config/dispatch-config及其余原参数，只删除--test-identity-file与其值；不加完整handoff runtime、不改端口、不启worker、不新身份。
当前source保护ref及上述两件消费接线未就绪，故无诚实可直接执行的完整激活命令。切换涉及原unit启动选择、session来源与TC服务必要加载，当前只读授权下全部未做；不以磁盘e21安装许可代替身份切换许可。

## 下一同号可执行检查点
A. 父桥小开01：将原已实现mapper+固定entry按e21/保留1c42a2db ops回执的代码面交两件同版delta（不重新设计身份系统）。
B. 原安维/小维ed43岗位承接：从原受控producer取得上述**一件原source登记交付**，或明确该producer登录用途尚未实现/未授权，不能再转称“外部source holder未知”。本轮记录已证producer现行五字段限制，不执行签发。
C. 真实ref到达即可先无登录构造source/受限mapper并仅回布尔；通过后在原明确切换授权内做最小加载。然后本人原合法身份只读tools/list→task_claim_targets。原未来全新无副作用合成task必须有对应合法task binding/登记入口，不拿旧task绑定假验新单，不用旧FAILED重投；自主唤醒领取→执行回传→非作者独立readback仍OPEN。

证据：SOURCE-REF-2231-safe.json；原候选SOURCE-CUSTODY-TRACE-1313、原安维SIGNER-PURPOSE-READBACK和MIGRATION职责登记。模型openai/gpt-6.1-sol。现场无写、工具均终态。GitHub续备份须以远端1c42a2db为parent保ops回执，不强推/覆盖。
