# fault-intake runpack2 — LIVE 事实校正后的原链最小接线（小开-04 串行续补，2026-11-30 22:08 Owner 令）

- 继承不重写：round-1 制品（`23315f42`/tree `dc9a0c32`，小维82实读签收、18hash/bundle/tar 已验、90 测试复用）**原样保留**，REPORT.md / A-SHA256SUMS.txt 未改动（本轮复验 `sha256sum -c` 全对）。
- 本轮 result：`09fd5874da91a870a669b5b2fdcbef8976adc7fe`（tree `b8cfc2f14e5302d371921f49bf76756c5d726117`），链 `02aa5bce → 170c6c3a → 6f0ac281 → 23315f42 → 09fd587`。
- 新制品：`fault-self-healing-runpack2-09fd587.tar.gz`（package2/）、`0002-Run-…patch`、`fault-intake-runpack2-09fd587.bundle`（02aa5bce..09fd587，verify OK）、`package2/release-manifest.json`（sha256 `7ed71c75f304…485254`）、`package2/SERVICE-WIRING.md`、`package2/RUNTIME-CONFIG.template.md`（含 LIVE activation 段）、`package2/PACKAGE-MANIFEST.json`、`result-runpack2-observer-wiring-37.log`、A-SHA256SUMS-RUNPACK2.txt（14 项，复验 OK）。

## LIVE 事实（只读实核，替代 round-1 的既有监督部署假设）

1. 现场**无** supervisor service/timer、无模板账号 → 不能把缺"监督绑定回执"当必然前置，也不新增 cron/unit。
2. tc477 安装线 = `1f163eff`-era：overlay `deploy/tc477-runtime-overlay-a8a72185/RESULT-FILES.json` 的 result_sha256 与 repo blob 逐一比对证实：live `task_supervisor.py`=`0bfb5760bbfb`、`native_development_executor.py`=`fc4976cb60bb`、`task_center_app.py`=`5d2bfc6bda7a` 全部精确等于 1f163eff blob；`fault_intake.py` 不在 47 payload 中（缺失证实）；`task_supervisor_runtime_entry.py` live 为旧面（`a4edfd98f4ac`，"entry同旧"证实）；runtime 确切 live hash 待小维 CHECKPOINT（未挂载，见阻塞项）。
3. 既有监督入口已在现场代码里：`TaskCenterHTTPServer.service_actions → CorrectionObserver.tick`（app 内建 flag `--correction-observer-interval` 180/300，无新线程/服务；status 已上既有 status 路由）。
4. live executor 的 FAILED receipt 已是 `reconcile_native_receipts` 校验的精确 canonical 形（九字段+digest evidence_ref，1f163eff 源码逐行核）→ **不碰 executor/launch/app/claim/dispatch 也能闭合原链**（01 WIP `task_center_handoff_launch.py` 未触碰，主仓 HEAD 仍 f5a4284）。

## 最小接线 delta（1 文件 +60/-1；无新功能）

`scripts/task_supervisor_runtime.py`：`CorrectionObserver` 增 `fault_intake_recovery()`，每次既有 interval 拍在只读观察之后运行——经**未改动**的 register-only fault_intake 路由消费 durable `FAULT_INTAKE_PENDING` marker 与 durable-receipt-无-ticket 缺口。收敛纪律：schema PRAGMA 与独立 tick 同一准入；库不存在/外来库只 HOLD 绝不创建；intake 任何失败仅记入报告，绝不影响观察结果；零 execute/claim/replay/dispatch；无新账号/unit/timer/cron/队列/线程/表/门禁。同时重新落地 round-1 未入库的 `tests/test_fault_intake_runtime_wiring.py`（round-1 提交时该文件 untracked，23315f42 未含——如实记录，本轮补正，不改已签收 commit）。

## 本轮验证（仅必要项，90 不重跑）

**37/37 OK**（`result-runpack2-observer-wiring-37.log`）= wiring 8（5 round-1 重落 + **3 新 observer**：live 形 receipt 缺口经服务环一拍闭合、幂等不翻倍、origin 不动；注入 intake 失败被包含且下拍收敛；缺库不创建）+ correction_observer 8（既有观察语义回归：仍 OBSERVATION_ONLY、无新写、no-new-thread 断言全过）+ task_supervisor_runtime 21。92 全量 1F7E、formal27 2F 记录保持，未列通过。

## 真实最短可安装组合与回滚（安装归小维，本 run 零安装）

ADD `fault_intake.py`(1bb9dc3d) → MODIFY `task_supervisor_runtime.py`(1cb52a5b) → MODIFY `task_supervisor.py`(0bfb5760→343f1abf，注：该 delta 含同分支已审前作 cfeff84/29ceaae/4c8a3c4 的 supervisor 面 + 170c marker 隔离，marker 隔离为装 fault_intake 后 D 片正确性所必需；不交 cherry-pick 变体以免第二谱系文件) → 可选（本机非必需）entry(→b9af62e9)+发布清单。激活=既有 app flag，180/300。回滚=删 ADD + 还三文件 before-hash（runtime/entry 以 CHECKPOINT 实测为准）；schema 未变故无数据回退；已登记 ticket/marker 属 canonical 历史保留（code revert ≠ data revert）。装后读回断言清单见 SERVICE-WIRING.md。

## 如实未完成 / 阻塞

1. **`CHECKPOINT-RUNPACK-23315F42-20261130.md` 仍未挂载本沙箱**（`workspace-repair-installer` 不在容器路径内；本轮起连续 7 次 inter-session 投递均无正文）。**请父转请小维只贴该文件有限文本**——唯一实测缺口=runtime 的确切 live before-hash（表中已标待核），其余 live 事实均已由 repo/overlay 只读证实。
2. FAULT_REMEDIATION ticket 在 MCP claim-targets discovery 的可见性：01 域，未越权（f5a4284 仅列 EXECUTOR-pinned；ticket 经账本快照/list_fault_tickets 可领可查，claim 走原路已通）。
3. who-presents 认证、真实 principal 注册：部署保管域（170c/6f 披露不变）。
4. local executor（TEST_FAILED 形）自动 intake 属可选后续，非本链必需。
5. 磁盘：临时 worktree 本轮再次删除；包体 55K+补丁 26K+bundle 25K，净增量 <150K。未 push；commit 统一由父协调。责任链不变：原 aea(170c+6f) → 小开-04(23315f42 → 09fd587) → 小维(安装+第5类现网验收)；未验前各跳责任保留。
