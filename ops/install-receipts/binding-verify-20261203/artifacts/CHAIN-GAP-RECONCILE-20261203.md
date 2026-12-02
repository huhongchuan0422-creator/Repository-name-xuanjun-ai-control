# CHAIN-GAP-RECONCILE-20261203 — 同版签发→接收→结果回执链 源码/实际安装差异核齐

Owner 12-03 01:59 派单：恢复五项、原作者续接、原号原会话。本席小开-01（唯一原TC源码writer，session c30f07e1，原任务 tc-real-development-20261123-4d99c26f2b07，spec/data未动）签收复述：

- 仓库/分支/提交：repo=`deliveries/tc-portable-source-20261127/repo`，branch `candidate/tc-producer-ledger-merge-20261117`，tip `4d9eba535c5267ab54c4981203b198888992e7a2`（tree `9e95e9ce`，tracked clean，仅既有pycache）。祖先链含 ops 回执 `1c42a2db`/`3a7f6d5f`。
- 首个未完断点复述：上轮断点A（两件runtime delta定点合并到e21交同版制品）=已完成（4d9eba5，9+4+10测试log在案）；当前未完断点=B——一件原source登记交付（config_file受保护ref+本人HOST_PRINCIPAL_BINDING_V1 signed developer binding）及其授权核定，归原安维/小维ed43岗位与父按原授权原文；其后才是C激活与本人只读readback。
- 已实读：两防回归MD（11-14两份）、开发9.3、9.13全文 PREFAIL-20261202-v1.2（§9.13.1-9.13.6含字典与岗位短条，本表按其§9.13.3版本映射/§9.13.5岗位口径组织）。ASSEMBLY-2129-20261130.md 路径 `/home/xuanjun_dev/.openclaw/workspace-repair-installer/deliveries/tc-successor-intake-20261128/` 本沙箱未挂载（ls 实证 No such file，未全盘重复查）；22:31/22:34父发安全摘录已足。
- 只读工具结果（本turn，均留档）：①`git rev-parse HEAD HEAD^{tree}`=4d9eba5/9e95e9ce；②`git log --all --since=2026-12-01 --format=...|wc -l`=0（无他人新提交/无未知外效）；③两旧worktree `git status --porcelain` 仅untracked pycache；④`git ls-remote origin` exit128 `Could not resolve host: github.com`（backup-20261203/lsremote-20261203.log）；⑤签发CLI实读：`host_principal_bindings.py main()` 具 `attest-principal`（role=developer）/`attest-caller`/`verify`/`provision-trust-root`，ROLES=('developer','independent-reviewer','product-acceptance-ai')。

## 逐跳核齐（同版=4d9eba5；现场态仅引用安维回执实证，未冒实测）

| 链跳 | 源码要素（blob / SHA256@4d9eba5） | 源码状态 | 现装状态（依据） | 缺口类别 |
|---|---|---|---|---|
| 签发-主体binding | scripts/host_principal_bindings.py（@4d9eba5 blob 5be176eb / SHA256 a2beccc0…） | **真实调用缺口已现场复现并定点修复**：隔离 round-trip 实证 attest-principal 产出的单主体 HOST_PRINCIPAL_BINDING_V1 无法被同 CLI verify 回读（落入 caller 分支误报 HOST_CALLER_FIELDS_EXACT；非静态推断，证据 sign-cli-roundtrip-1/verify.err）。result `d3d5c69`（blob 4c98af9 / SHA256 d576f372…）仅按文件既有 kind 字段补分发，验签/岗位/task/期限/锚/签名规则零改动；三角色 map 与 caller 文档两原分支行为回归保码。 | 待安维只读比对后随同版包装（上轮 2 件包作废，改用下方三件套） | 修复已入仓；安装=安维串行 |
| 签发-owner_grant(领取用) | development_identity_adapter+现场grant_signer(fd5c391a，五字段) | 原样保留未动 | 现场在册；其HOST_PRINCIPAL_BINDING_V1=false属该工具原限定用途，主体登记不应改名复用grant_signer，应沿host_principal_bindings原CLI | 授权核定（父按原文，非代码） |
| 登记-config装配 | TC_HOST_PROVENANCE_CONFIG_V1 schema常量于 task_center_provenance_source.py:30 CONFIG_KIND | 消费端已实现；生产端=保管岗按schema手工落一件0600 JSON（principals[].username/secret_sha256/role/binding+trust_root_fingerprint取自上CLI输出，无需任何新代码） | 现登记六件 is_formal_source=false（22:31 SAFE.json），config ref=UNKNOWN未交付 | 数据缺件（见下§ed43） |
| 接收-装配 | task_center_provenance_source.py 30147cdd/842fe40d…（含DevelopmentExecutorMapper）+ task_center_development_identity_entry.py 59dde5a0/284a6a84… | 已齐（f5+本合并；源码侧无剩余缺口） | 现场provenance_source=c61b07c7旧版、mapper=false、entry=false（22:34）→本席同版包即缺件 | 安装（本包2件，交小维-01串行） |
| 接收-session/OAuth | consumer 8b16833f/002568cb…，runtime 59c73ef0/143a0d82…，backend c091f6cb/ce1e1e48…，session_auth 80274d98/265860c7…，mcp_auth 0816e2a7/e76e43f5… | 原样未动 | f5系现场在册（22:28逐件1635校验含f5原件） | 无 |
| 领取/发现 | mcp_claim dd7dc5ae/69f9a7f9…（task_claim+status+targets+f4/renew）+dispatch 1d00dedf/a2d66249… | 已齐 | 已装（22:28含f5两件原字节） | 无 |
| 执行→结果回执 | launch 1424187/4daa2563（db_path已thread）、supervisor fbf3980c、fence edba13a3、native b4435f3e/450ba20a、intake(6f0ac28系E1 reconciliation)、completion/recovery/status readback路径 | 已齐（receipt→自动补ticket/refs即E1为6f0ac28祖先件原样） | 已装/未激活bootstrap=现direct app，launch现装未加载（22:28加载事实节）| 无源码缺 |
| 激活入口 | unit启动脚本选择+两保护ref参数+去--test-identity-file | 属现场变更 | 全部未做（22:31"当前只读授权下全部未做"） | 安维动作+父切换授权，非代码 |

## ed43 交付路径与具体缺件（不猜账号、不改权限）
岗位：原安维/小维ed43（保护域 /var/lib/xuanjun-task-center-test/authority/，服务身份 xuanjun-task-center-test）。一件交付=
1. config_file 绝对保护引用（路径仅ref）+ hash/owner/mode + source版本标识；kind=TC_HOST_PROVENANCE_CONFIG_V1、tenant/task=原号、trust_root_fingerprint=原项目根（现场可复用锚 owner_public_key.pem 与服务root同对象=true，22:31）。
2. 本人binding：沿原CLI `python3 host_principal_bindings.py attest-principal`（持原私钥保管链，本席不接触键）产出 role=developer、subject=原canonical owner事实、同tenant/principal、同原task、当前有效期的 HOST_PRINCIPAL_BINDING_V1。
3. 对父桥仅回布尔/非秘密：验签通过/未过期/唯一EXECUTOR精确匹配/本人凭据由合法持有人保管确认——任一为否则明确 NOT_PRESENT，不重置不签发不复制fixture。
4. 授权核定：原host attestation授权存在≠该部署用途已批（22:31）；由父按原授权原文核定producer登录用途，本席不自行开权限。
现场读回另加一项：现release内host_principal_bindings.py与上表SHA256逐项比对（只读）。

## 同版制品与回退（本轮更新：三件套，旧2件包作废重发）
- 链 tip：`e21afef → 1c42a2db(ops) → 3a7f6d5f(ops) → 4d9eba5(两件port) → d3d5c69(签发回读修复)`，result tree `96b56121c4cedc4e966468f8c943973149a36df7`。
- 安装包：`backup-20261203/full-line/` 恰 4 个 ordered patch（含两 ops 回执件）+ `formal-identity-full-e21afef-to-d3d5c69.bundle`（verify OK，tip d3d5c69）；增量单件 `verify-cli-fix-d3d5c69.bundle`（prereq 4d9eba5）。runtime 三件：provenance_source `842fe40d`、entry `284a6a84`、host_principal_bindings `d576f372`（before 分别 c61b07c7/无件/a2beccc0，均现场 before manifest 为准）。
- 测试证据：新 `tests/test_host_binding_verify_cli.py` 3/3 OK；修复后消费面 test_host_principal_bindings+delta **17/17 OK**、assembly **4/4 OK**（result-assembly-after-verifyfix-4.log）；旧 9+4+10 已录不重跑。
- 激活命令模板不变（两保护选择器+去--test-identity-file）；ed43 交付件中的 binding 现可用同一 CLI attest-principal→verify 自回读布尔，无需任何新工具。
- 回退：还原 host_principal_bindings.py 至 a2beccc0 即卸本修复；其余同旧述；正式session/数据副作用 git 回退不撤销，先同task只读对账。

## GitHub备份断点（留证不绕）
两次真实 ls-remote 尝试均 exit128 `Could not resolve host: github.com`（lsremote-20261203.log / lsremote-retry2.log，2026-12-03）；沙箱无 DNS，未换道未强推。上次成功远端态=安维 22:28 非强推至 e21afef+API读回（CHECKPOINT-LAUNCH 在案）。待办：维护宿主沿原通道以远端 tip 为 parent 普通 push 至 `d3d5c69`（链含 1c42a2db/3a7f6d5f/4d9eba5/d3d5c69 全祖先后代，FF 可直推）；本包 `full-line/` bundle 可作同版校验源。

## 唯一未完断点
B（上表ed43一件交付+用途授权核定）。源码与同版制品侧本席无剩余缺口；B到ref后按22:34检查点C串行（无登录构造source/mapper仅回布尔→获准最小加载→本人tools/list→task_claim_targets只读）。正式身份同号全链独立验收前，本席不称完成。
