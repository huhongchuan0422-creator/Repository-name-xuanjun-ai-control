# 邮箱维护最小可执行包（候选 3005ca82 + 受支持入口 + 安维交接）— 2026-12-03 developer

<!-- project: path:/home/xuanjun_dev/.openclaw/workspace-developer -->
本文件只汇总"可直接执行"的最小面，不新造功能、不造业务编号。版本链与证据同 `email-d925-verify-adapter-20261130/`（本包所在目录），候选未变：result=`3005ca82052165c250ce081a55f26b01cbbf73cc`（父恰 d9259aec，tree `c45887aedaccc874e3ae006f82825ec484aee7aa`，分支 `fix/pr122-local-mail-verify-20261130`）；tar `014494727bb6e35cd055f604e9dc2e5a216ccff937096ffdd44202e588abadeb`（275/274），manifest `725de8684669ad003d7647662344622d7a060ef81228330b29e56e39e6f424ca`。

## 1. 受支持固定应用动作（邮箱应用层，全部一次性、无监听、LOCAL_ONLY）
入口固定为 `python3 -B -m scripts.pr122_customer_ops <action> --input <单文档config>`，四个动作名即维护固定面：
| 动作 | 性质 | 用途 |
| --- | --- | --- |
| `local-mail-status` | 只读 | 应用 effect/status 探针：sink 快照+只读 control join+outbox 计数+判定 NO_EFFECT_YET / LOCAL_PERSISTED / UNCERTAIN_RECONCILE_REQUIRED+两模块 implementation_sha256。零创建、无需 keys。 |
| `local-mail-drain` | 写(独占树内) | 单次 LOCAL_ONLY 合成 drain（既有 d925 动作，未变）。 |
| `local-mail-readback` | 只读 | metadata-only 读回（既有，未变）。 |
| `local-mail-verify` | 组合 | status→恰一次 drain→readback 一次性链。 |

不变量：所有响应 `network_delivery=false`；LOCAL 记录=本地持久化证明，非真实收件；UNKNOWN 只报告、任何动作都不自动重执行旧单；`local_mail` 字段仍是唯一路径源且严格 {mode,root,sink}；真实 Hosted 链一字未动。

## 2. 维护固定动作/caller绑定 的实测缺口定性（2026-12-03 复核）
- 代码侧（本仓）：固定应用动作四项齐备（上表即"受支持入口"）；3005ca82 起 run-staging 缺失的两类接口（只读 effect/status、单次合成链）在应用层已有可调用面。本轮无代码 delta。
- 非代码侧、不能由本仓伪装成代码缺陷补齐的：
  1. caller 可信绑定：**仅为接收契约需求，非既有绑定事实，亦非小安扩权许可**（补件定性，见 §6）。按 1828 合同，安装记录接口=待补：固定 `app-775-local-only` / uid 1002 / 精确可信 caller，且 status、单次 LOCAL_ONLY drain、metadata readback 三者分开——该 schema 尚未生效；补合法接口归原维护交付岗 repair-installer，不由 installation 6601834c… 自行找入口（660=接收岗，非业务号，原号待核如实保留）。三元组候选值（source_commit=3005ca82… + manifest_sha256=725de868… + status 输出内 ops=993a8212…/mail=68de1757…，evidence/05 实录）只作对账材料，待合法接口交付后由绑定岗核对，本仓不自行宣称已绑。
  2. run-staging 本体接线（把 local-mail-status 调用接入 staging、remoteEffect UNKNOWN 时 reconcile-不重跑）：安装侧改动，不属本 writer 范围；本仓不改 run-staging/SSH/systemd。
  3. 真实 Hosted 投递/安装/实例化：沿原小维 03 与 660 链原批准通道续，不在本包。

## 3. 一次性执行最小命令（安装/启动/读回/回退）
```
git fetch pr122-local-mail-verify.bundle fix/pr122-local-mail-verify-20261130
git rev-parse FETCH_HEAD   # ==3005ca82…；父恰核 git log --format='%H %P' -1 FETCH_HEAD
# 解包 pkg1 tar 或直接用该 commit 树；libs=已验证钉死 wheels(cryptography46.0.3+cffi+pycparser) PYTHONPATH，无 pip
WS=$(mktemp -d /tmp/email-d925-verify.XXXX)   # ≠/var/lib/xuanjun-customer-center 且 ≠/etc/xuanjun-customer-center 之下
# $WS/local.json 按 deploy/pr122-customer-center/local-mail-entry.example.json 模板填（值全合成）
python3 -B -m scripts.pr122_customer_ops local-mail-status --input $WS/local.json   # 预期 effect=NO_EFFECT_YET，零创建
python3 -B -m scripts.pr122_customer_ops local-mail-verify --input $WS/local.json   # 预期 readback.records=1 ACCEPTED/LOCAL_SINK_PERSISTED
python3 -B -m scripts.pr122_customer_ops local-mail-status --input $WS/local.json   # 预期 effect=LOCAL_PERSISTED
rm -rf $WS   # 回退即全清：无服务、无监听、无系统路径
```
生产路径冒充必非零退出 LOCAL_ONLY_PRODUCTION_PATH_FORBIDDEN（evidence/05）。

## 4. 测试复用口径（只测真实 delta 原则）
本轮零新代码→零新测。既有回执仍有效：8/8（含 4 例 status/verify）、41/41 supplier 族、ops 邻接失败集与 d9259aec 基线逐条相同（4 例既存 root/现网姿态环境失败）。如需最小复核仅跑：
`python3 -B -m unittest tests.test_pr122_customer_local_mail_sink`（8/8）。

## 5. 缺件状态更新（已由 main 补件，原文摘要见 §6；不再全盘找原件）
原 §5 索取的三件已由 main 实际读取并原文摘要送达（2026-12-03），本包据此区分事实/待交项如下。原任务资料补件，不重派开发、无新代码 delta、不重复测试/安装。

## 6. 补件原文摘要（来源=workspace-repair-installer/deliveries/email-d925-scope-readback-20261130/，由 main 实读转达，2026-12-03）
- `HANDOFF-CAPABILITY-1828.md`：**事实**：原交付尚未包含该能力；1441/run-staging.py 只有固定 runtime 准备、版本读回及准备 receipt，无应用 effect/status/drain/readback 工具 schema；installation caller 绑定=NOT_DELIVERED。**归属**：原维护接口负责人=repair-installer，不是 installation 660 自行找入口。**待补合同（非已生效 schema）**：固定 `app-775-local-only` / uid 1002 / 精确可信 caller；status、单次 LOCAL_ONLY drain、metadata readback 三者分开。**禁令维持**：不新增 root wrapper、不改 ACL/sudoers、不 UNKNOWN 重跑。
- `ROUTE-RECOVERY-1352.md`：**事实**：旧 SSH→root Python→内部 uid 1002 只是历史固定 prepare-runtime 能力，不等于本次任意 root stdin 许可；run-staging 有 mkdir/chown/写 receipt 副作用，不可重放；无可执行的同目标应用 action 入口；原 source 路径只作定位，不能声称已合法可调 status。**有效面**：应用 scope 13:47 许可有效、不需重复申请；但受控绑定/操作契约未交（待交项）。
- `INSTALL-1347-RESULT.md`：**事实**：原 `sudo -n -u #1002 -- /usr/bin/python3 -B -` 结果 SSH_EXIT0/REMOTE_EXIT1（"sudo: a password is required"），stdin 未运行；未成功核远端 host/uid/app/receipt；effect=UNKNOWN。没有已绑定 commit/manifest/caller 事实可填；result d925/原包证据可复用；NOT_INSTALLED/NOT_RUN/NOT_OBSERVED 保持。

### 本包相应更正（仅文案，源码未动）
1. 第 2 节 ① 已从"由小安绑三元组"改为"接收契约需求（待交项）"；小安 660 仍接收岗，不扩权。
2. 本仓候选 3005ca82 的四个固定动作是**应用侧可调用面**；在 repair-installer 交付合法接口/合同 schema 之前，不声称任何远端已合法调通（status 可调性=待交项，非事实）。
3. 维护接力现状：**事实**：原小维 03 aa281 已实交本轮维护接力；run `c9bf05b6-f678-414e-a56f-07871ecb7dbc` accepted，职责=核后继合法绑定及既有远端备份；不安装、不借 root 绕拒绝。sandbox DNS 缺口由原维护线解决，本会话不再复核远端。
