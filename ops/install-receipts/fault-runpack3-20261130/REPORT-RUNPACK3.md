# fault-intake runpack3 — live-preserving 合并交付（小开-04 串行续办；Owner 22:51/23:03 令，2026-11-30）

- result：`6770a98e6c85f83dc19640e3c712349b3e48c890`（tree `9ff8b76975098b7bf80711fa8aa63cf633787193`），链 `02aa5bce→170c6c3a→6f0ac281→23315f42→09fd587（均保留未重写）→6770a98`。
- 本轮制品：`package3/`（fault-self-healing-runpack3-6770a98.tar.gz：4 脚本+deploy 模板+release-manifest.json sha256 `51f48e428fc0…71185`+PACKAGE-MANIFEST+SERVICE-WIRING+tests-preserved）、`0003-…patch`、`fault-intake-runpack3-6770a98.bundle`（02aa5bce..6770a98 verify OK）、`result-runpack3-merge-85.log`、A-SHA256SUMS-RUNPACK3.txt。

## 两 diff 全文实读与方向核对（不跨区等待）

方向确认：`--- live / +++ package2候选`，'-' 行 = live 独有（接收提醒成果），'+' 行 = 候选独有（fault 隔离/recovery）。据此还原：**live runtime 字节 == 本仓 `27af2d0:scripts/task_supervisor_runtime.py` blob**（现场实测 sha `ad4805b3…` 与该 blob 文件 sha256 逐字相等，本沙箱 git 实算证实）；live supervisor（`4ede7b5b…`）不在本仓任何可达 blob（含 --all/--reflog/全 blob sha 扫描），且 22:51 转抄文本自证重建亦不等（fc523836/5ededec0≠4ede7b5b）→ live 文件原件仅存在于现场（/opt、gateway-exec、repair-installer 路径本沙箱均不可达，均只读核过边界未强行触达）。

## 两处回归的修正方式

1. **runtime**：直接从 **live 精确字节** 重建，再做纯叠加——difflib 证明相对 live base **0 行删除**、+69 行（tick intake recovery 段、report `fault_intake_recovery` 键、observer `fault_intake_recovery()` 与 status 合并、诚实 docstring）。`tick(alerts_only=False)`、`--alerts-only`、`received_alerts` 评估与 observer `received_alert_state/count` 全部原样在位。result sha `bda07b0b662d5d59…445d24`。
2. **supervisor**：候选文件 + 逐字恢复 live 独有区（`RECEIVED_ALERT_THRESHOLDS(180/300)`、`received_alerts/received_alert_status/received_alert_delivery` 三方法、due_outbox `RECEIVED_ALERT_%` 排除与 EXISTS 分支、outbox_result `RECEIVED_ALERT_REQUIRES_TRUSTED_TRANSPORT_RECEIPT` 守卫——文本取自其来源 commit `27af2d0` 的 git 原始字节，非人工转写），同时**保留全部 fault 增量**（due_outbox `fault-intake-pending` 排除与 fault EXISTS 分支并存、outbox_result ticket+refs 闭环分支并存）。result sha `b944301609065652…03849`。
   - 如实边界：live supervisor 原件不可达，其超出所给两 diff 的任何额外字节无法由我复制；**功能契约已用该血统自带的 20 项接收提醒测试对本合并文件全绿证明**，安装前小维按 CHECKPOINT 既定「实际manifest前像复核/DRY」对 text 做最后核（非新增门禁，是原有验收步骤）。
   - 撤回 23:03 令点名批评的错误立场：不再以「避免第二谱系」拒绝保全已装功能；233/09fd 历史未重写，仅新交同版差异。
3. `fault_intake.py` ADD 方向经 CHECKPOINT 确认正确，字节未变（`1bb9dc3d…`）；entry 本机不装（`a4edfd98…` 现场旧面 == 6f0ac281 该文件字节，已证），包内仅供未来 release-tree 宿主。

## 验证（仅必要 delta；37/90 复用未重跑）

**85/85 OK**（`result-runpack3-merge-85.log`）= received_alert_supervision **20**（179/180/299/300 边界、重启去重、scan ladder 隔离、alerts-only tick、observer due-alerts 只读、delivery seam、reclaim 重绑）+ fault_intake_runtime_wiring **8**（发布 fail-closed、verified 图 receipt→tick→claim→回写→读回全链、observer 环缺口闭合幂等、失败包含、缺库不建）+ correction_observer **8** + task_supervisor_runtime **21** + fault_intake_delta **28**。92 全量/formal27 记录不动。无新门禁/防御/账号/unit/timer/线程/表；01 的 launch/claim/dispatch 与 c13 两消费文件零触碰（主仓现 HEAD `4d9eba5` 系其线推进，未动）。

## 激活语义（如实，不当零写）

现场 observer 已 300（/proc 实证），安装=替换两 payload 文件+原 TC 服务一次加载（常驻 import），不触 Gateway/unit/config。**register-only≠零写**：合并字节加载后，既有恢复扫描按账本全量走 durable canonical FAILED receipt 事实，对**既存旧 FAILED 来源**首拍自然登记 fault ticket/marker/refs（slice E 设计行为；绝不 execute/claim/replay/dipatch、origin 不变）。不为此新造过滤/队列/门禁；不为看 nonzero 数字主动回放旧单。既存 receipt 恢复范围交父/小维在激活窗口确认（CHECKPOINT 原文义务）。

## GitHub

`2ac473f7b71125a78b275d45631473d5fdfe4c6c`（作者 huhongchuan0422-creator，22:50:35+08，含 CHECKPOINT/制品/两 live diff，前序 e59b597→3a7f6d5）已在本仓对象库确证存在，链完整；本沙箱三次 `ls-remote` 均 `Could not resolve host: github.com`（无出口 DNS，前轮亦同）→ **远端核证未完成**：本仓 `fault-self-healing-v1-runpack-20261130/` 全套 runpack3 制品（tar/bundle/0003-patch/85log/package3/本报/sums）待在网通道沿原 backup 线**追加**（不强推、不改 2ac473f7 及前序），推后 ls-remote 核 tip。此为唯一未闭环运维项，非代码缺口。

## 磁盘与边界

临时 worktree 交付后删除；runpack3 净增约 160K（tar 60K+bundle 37K+patch 56K+log/文档）；未安装、未重启、未触 DB/WAL/历史 events、未发外消息、未写 /opt。责任链：原 aea(170c+6f) → 小开-04(233→09fd→**6770a98**) → 小维（前像 DRY＋替换＋一次原服务加载＋激活窗口范围确认＋远端备份追加）。
