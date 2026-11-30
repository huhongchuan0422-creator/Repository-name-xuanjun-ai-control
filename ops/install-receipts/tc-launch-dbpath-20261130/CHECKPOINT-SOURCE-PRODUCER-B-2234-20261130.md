# 原430/c30f B：原授权原文与受控producer能力

核验时间2026-11-30 22:35:14+08。原安维小维ed43职责本席承接，不等待未知外部holder。只读指定历史消息、原交接、现producer源码AST；未执行producer、签发、hand-off、登录或source构造，无私钥/凭据读取，无unit/身份/权限/模型/DB/WAL/旧单变更。

## 1 原授权原文已直接核到（不是只引旧报告）
经sessions_search定位主会话Owner消息om_x100b7fa146d7fca4c06762aa1fcdd57（messageId bb05ccfc-a93c-4ace-9a74-54b53d06de69），sessions_history limit1取得完整user原件。其引用的请求明确：仅原低风险任务建立项目隔离身份、小维托管首次项目密钥、小开开发、小审/小验非作者核验，沿原任务租约，由项目受信宿主提供真实调用身份，保数据同一任务正式承接；不其它项目/生产/全局权限、不需发送密码；“后续实现和安装由我们完成，不再逐步索批”。Owner答“批准”。
同时直读原安装派单167564…/317bece3…：明确三岗位真实受信宿主绑定、首次根托管及同task有限有效期。

### 可核授权判断（分开，避免再泛报无授权）
- 原同task项目根/三岗位host attestation及实现安装范围：**已授权=true**。不能重批或把历史受控工具缺能力说成Owner没批准host身份。
- 在这条原身份上用已实现source/consumer接入原链：属于既有身份消费方案，**没有必要另选provider或重批相同开发/安装范围**；但本轮没有获准改unit/切身份，实际激活仍NOT_RUN。
- “新建/重置本人登录凭据，把受限owner_grant签名入口的部署allowed_use扩成正式登录登记”在这份原文中**没有明确逐字指示**；原文也不禁止保管侧私下使用本人已有合法凭据。能否作为同一原身份的必要实现由父依据完整现行授权确认，**本轮只能记NOT_PROVEN_FOR_NEW_CREDENTIAL_ENROLLMENT，不断言全历史绝无授权，也不据宽泛批准自行扩签或造账号**。
- 因而应纠正旧记录“没有host attestation授权/必须重新批准原身份”的解读；但不能把“已有host attestation范围”偷换为任意签名或任意新凭据用途。

## 2 已部署受控producer确缺该能力=true
原路径 /var/lib/xuanjun-task-center-test/authority/grant_signer.py。
现SHA fd5c391ab2b3702ab7e0a187244ac1d4b57a700799314f6839fefb1ad60654eb，与原EXCHANGE-FOR-3147及permission_metadata登记吻合。
原入口main()无命名参数parser，位置参数sys.argv[1]为owned0600 JSON输入；仅允许五字段issuer/subject/developer/contract_sha256/valid_until。原main使用既存保护私钥签canonical五字段，stdout输出签名结果供原保护调用者消费。不能把stdout直接引入模型/普通日志。
AST确认不存在HOST_PRINCIPAL_BINDING_V1载荷分支，也无纯现有主体续期/登记source分支；本轮未运行任何输入正负例。
原已实现host_principal_bindings.py::sign_principal_binding(private_key_file,role,subject,tenant_id,principal_id,task_id,expires_at)生成kind/role/subject/tenant_id/principal_id/task_id/trust_root_fingerprint/expires_at+signature。它是已有签发原语，但直接私钥CLI不是当前受限producer的替代通道。不能据函数存在绕过原allowed_use。
原rw_svc.phase_handoff会签主体同时做stateful handoff，不是可重放的纯登记producer。本轮不执行。

## 3 交小开最小代码边界（不由安维亲写；不是新通用签名器）
**修改原grant_signer.py既有受控入口**，保留五字段owner_grant分支字节/语义；新增单一固定“原已批准主体attestation”分支。沿原服务身份、原根私钥使用引用和保护目录，不改ACL/unit/账号，不另建issuer/key/服务。代码交付不等部署用途已放行。

建议最小输入（仅保护引用，不收任意payload/私钥路径/username/password）：
1. existing_bindings_ref：原已签名bindings.json，作为role/subject/tenant/principal/task/anchor固定真值来源；原签名必须真，不用名字生成身份。
2. approved_authority_cutoff_ref：原同task当前已批准authority截止的保护回执，派生expires_at，不由请求随填、不超原scope；不能重跑owner_grant renew或DB/lease动作。
3. operation_ref + protected_output_ref：原维护操作的幂等/结果对账引用，输出仅原已允许保护目录；未知结果先查已有产物而不盲签。
原anchor/private-key ref固定在现producer保管配置，不接受请求覆盖。该分支先只覆盖原同task原signed developer一条（如父确认其它原三岗位需同范围再按既有白名单，不暗加角色）。过期旧签名可作为身份来源待续，但不能当当前登录有效。

最小输出：原保护ref内新的HOST_PRINCIPAL_BINDING_V1签名件；对外仅output_ref、operation状态、old_identity_fields_unchanged/anchor_valid/expiry_within_authority等布尔，**不输出subject/principal/signature/secret**。
不创建TC_HOST_PROVENANCE_CONFIG_V1凭据摘要，不读/生成/重置本人secret，不构造session/OAuth，不调handoff/register/claim/execute，不改旧库。原有binding登记能力和本人凭据保管是两件事，不能一口包进任意JSON签名。
后续如确需组装source config，只能消费本人原受控凭据保管ref（若没有则准确返回该缺件），由原保护配置通道落正式source登记件，模型不碰值。现行保护source ref尚未取得，所以本轮无法做真实source/mapper无登录构造；没有伪造fixture跑绿。

## 4 原权限边界与下一动作
无需新授权：追溯原件、读元数据、交上述限制性实现规格、开发合成隔离测试、已授权范围内保持原f5/e21与c13消费WIP不变。
本轮未实施：扩部署signer用途、新凭据登记、source写入、unit切换、TC重启、本人登录/refresh或网络发现。
如父核完整现行授权后认定原身份范围已足够覆盖受限host binding producer，可直接交小开实现，无需再请Owner重复批准host attestation。若须新增的实际行为是“登记/重置本人新凭据或更改现部署allowed_use”，只需明确这个窄用途，不重批项目/安装/源码，不要要求Owner找holder或发秘密。
下一原同号检查点：原受限producer代码/用途落位（若需要）+本人合法现有凭据保管回执→正式source保护ref/有效绑定布尔；消费delta由c13小开01续合。本席取得真实ref后先无登录source/受限mapper布尔，再按已有合法身份只读tools/list/task_claim_targets。新合成任务仍须原对应准入，旧FAILED不重投；正式自主发现→领取→执行→回传→独立readback保持OPEN。

实际模型openai/gpt-6.1-sol。所有工具终态，工作只产生原目录本检查点与GitHub脱敏增量证据。
