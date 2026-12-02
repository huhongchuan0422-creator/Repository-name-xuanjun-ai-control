# email-d925-verify 邮箱应用层 effect/status→单次drain→metadata读回 候选 — 2026-11-30 developer

<!-- project: path:/home/xuanjun_dev/.openclaw/workspace-developer -->
沿旧代码续接，不从零重写。Base=d9259aecd1365156012036e321b7555ecaf3b970（d925 交付 LOCAL_ONLY 入口，原样保留未动）；Result=`3005ca82052165c250ce081a55f26b01cbbf73cc`（父恰 d9259aec，tree `c45887aedaccc874e3ae006f82825ec484aee7aa`，新分支 `fix/pr122-local-mail-verify-20261130`）。repo=`deliveries/email-a847-rebase-20261129/git-a8477a5`（唯一 worktree；`fix/pr122-local-mail-sink-20261130` 仍==d9259aec、`fix/pr122-login-mail-entry-20261130` 仍==775d82c2，均未移动；旧包 `email-775-local-mail-sink-20261130/` 全部原件字节未触碰）。本 run 只写邮箱源码候选，TC/南川/现网零接触；不占 TC 号、不造业务编号（交付维护 a5cd5b89-8feb-4127-b42e-54eecdeb50b8 与 installation 6601834c-c5a3-44ba-86f6-4426ae291ea5 为父侧既有挂接目标，原号待核，本候选仅引用不新建）。

## 首缺（父已核实，本轮补的准确第一缺）
run-staging 侧仅 runtime/版本：邮箱应用无只读 effect/status 接口、无安装调用方可绑定的单次合成链。本轮即补该缺（应用层，不动 run-staging 本体）：

## Delta（4 文件，全在 d925 已评审 LOCAL_ONLY 入口之上）
1. `scripts/pr122_customer_ops.py`：新 `local-mail-status`=只读 effect/status 探针——sink metadata 快照 + 只读 control join（与 readback 同 SQL，抽为 `local_sink_control_states` 复用，readback 行为逐字不变）+ outbox 状态计数 + 诚实判定 `NO_EFFECT_YET/LOCAL_PERSISTED/UNCERTAIN_RECONCILE_REQUIRED`（UNKNOWN 只报告、绝不自动重执行）+ 两邮件模块 `implementation_sha256`（runtime stage 同款 digest 绑定样式）+ `network_delivery:false`/`effect_scope:LOCAL_PERSISTENCE_ONLY`。新 `local-mail-verify`=约定链"只读status→单次LOCAL_ONLY合成drain→metadata-only读回"一次调用、每调用恰一次 drain。main() 两 action 加入原 LOCAL_ONLY 路由（生产 host/euid 门之前，同 d925 理由），choices 同步。无新路径源、无新门禁模型、无新身份/签名/授权平台。
2. `tests/test_pr122_customer_local_mail_sink.py`：+4 例（status 只读零创建/无 keys/实施 digest 绑定；verify 链单 drain 纯 metadata；uncertain 不重执行（行态/sink 字节前后恒等）；status/verify 生产路径与 HOSTED 形态拒绝）。零写证明口径：sqlite mode=ro 连接会刷新 -shm/-wal 瞬时旁路（与已评审 readback 完全同因），故以 sink 记录字节+控制行语义为证，非 fs 恒等——如实注明。
3. `deploy/pr122-customer-center/local-mail-entry.example.json`：notes 补三链动作、目标=单文档 local_mail 路径、调用方=执行一次性 CLI 的既有 operator/uid 引用、安装记录绑定归持既有记录的安装权威；schema 一字未改（`local_mail` 仍严格 {mode,root,sink}）。
4. `deploy/pr122-customer-center/LOCAL_MAIL_VERIFY_CHAIN.md`：新候选 runbook（启动/回退/仍需真实绑定项），随包自动纳入（builder rglob deploy 目录）。

## 证据（真实新差异；旧证据复用未重建）
- `evidence/01`：同一新测试文件跑在 d9259aec 纯净归档 → 新例 KeyError 'protocol' 等 3 错（首缺实证）。
- `evidence/02`：本树 8/8 OK（旧 4 例逐字通过=旧行为未变）。
- `evidence/03`：supplier 邮件族 41/41 OK（HANDOFF §3 原口径）。
- `evidence/04`：ops 邻接 9 套 146 例：与 d9259aec 基线（142 例）失败集逐条相同（4 例为需 root/现网姿态的既存环境失败，非本 delta 引入；+4 全过）。
- `evidence/05`：一次性 CLI：pre-status 零创建→verify 单 drain→post-status LOCAL_PERSISTED/records=1→生产路径冒充非零退出→rm -rf 全回退；`ss` 无监听。
- `evidence/06/07`：原 builder 双跑逐字节同 tar `014494727bb6e35cd055f604e9dc2e5a216ccff937096ffdd44202e588abadeb`（275 members/274 bound），manifest `725de8684669ad003d7647662344622d7a060ef81228330b29e56e39e6f424ca`，source_commit 3005ca82；解包树直跑 8/8+41/41、274 件全字节重验 True。旧 d925 包（274/273，ec881368…）保留不覆盖。
- 依赖：复用已验证钉死 wheel（community-fixed-cashier-fullchain-20261124/delta-env：cryptography 46.0.3+cffi+pycparser）解包 PYTHONPATH 方式，无 pip、无新依赖；测毕清理解包目录。磁盘 delta ≈ +13MB（bundle 12MB+包 0.8MB），df 97%（2785M avail）如实记。
- 9.3 口径：`docs/development/DEVELOPMENT_V27_ECOLOGY_V11_20261014.md` §9.3 本会话实读（SOURCE_COMMIT/ARTIFACT 绑定、BUILD_ONCE_DEPLOY_MANY——本候选即同产物双跑+解包复验）。两防回归 MD（dev9.3）经 20261129 RECEIPT 证实不在离线快照且未挂载于本 sandbox，未读，归主通道仓库核对（见"缺件"）。

## 边界遵守
未 push/未触 CI/未安装/未执行真实 drain/未发邮件验证码/未触供应商/生产/SSH/systemd/run-staging 本体/DB·WAL·任务状态；无 root wrapper、无 sudoers/ACL、无远端绑定、无新监听端口/权限；本地 sink 全程只作本地持久化证明（network_delivery=false 为构造不变量），未冒真实收件。现场（run-staging/现网）保持现状——本轮仅代码候选。不能把本代码适配当维护权限已交。

## 仍需原安维/小安真实绑定（本候选不能自授）
1. installation 记录 ↔ 本候选三元组绑定：source_commit 3005ca82 + manifest_sha256 725de868… + 运行时 implementation_sha256（status 输出内）须由持既有 installation 记录的一方在其通道内核对签收（原号待核，不由本仓创号）。
2. run-staging 调用方接线：把 local-mail-status 只读探针接入 staging 流并保持 UNKNOWN→reconcile-不重跑语义，属安装侧改动，不在本 writer 范围。
3. push/CI 正式 artifact、1441 实例化、Hosted 真实投递、E1/PROBE/SecretRef：原批准通道续，见 HANDOFF-XIAOWEI.md。

## 缺件（请父按准确单件提供，勿让用户重交全部）
- `/home/xuanjun_dev/.openclaw/workspace-repair-installer/deliveries/email-d925-scope-readback-20261130/{HANDOFF-CAPABILITY-1828.md,ROUTE-RECOVERY-1352.md,INSTALL-1347-RESULT.md}` 未挂载进本 sandbox（host 路径与 find 全盘均无）。
- xuanjun-development 两防回归 MD（dev9.3）原文件（同上，不在离线快照）。
本 run 未因缺件虚构其内容；父摘给的 run-staging 事实（仅 runtime/版本、无应用 effect/status 与 caller 绑定、remoteEffect UNKNOWN）已作为缺口依据使用并标注来源=父简报。
