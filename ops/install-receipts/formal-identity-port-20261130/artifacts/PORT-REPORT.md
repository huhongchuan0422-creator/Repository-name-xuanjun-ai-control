# formal-identity-port — 旧候选1b6ccf19两件delta定点合并到e21线（2026-11-30 22:34派单）

执行模型：本 session 实际执行环境=/workspace 沙箱容器，python3.11.2 + 原 python-env cryptography 42.0.8。小开-01 原任务原会话续做，唯一 TC 源码 writer。

## 基线实核（不覆盖WIP、不强推）
- 本地：`git cat-file` 实证 `1c42a2db`（Back up TC launch db_path install receipt…，parent=e21afef）与 `3a7f6d5f`（Record exact original TC source custody…，parent=1c42a2db）两 ops 回执 commit 均在仓对象中，`-- scripts tests` 与 `e21afef` 逐字节同（CODE-IDENTICAL 双向核过）。
- 远端：沙箱 `git ls-remote origin` 真实失败（Could not resolve host，remote-readback.log），GitHub 远端未由本席核实——续备份须由父沿已成功的维护宿主通道以 `1c42a2db` 链为 parent 普通 push，不冒称已同步。
- 本合并基线：fast-forward 原分支至回执 tip `3a7f6d5f`（e21 代码+ops 回执，非新树），结果 commit 恰以 `3a7f6d5f` 为 parent，两回执保持祖先链。
- 旧候选 `candidate/tc-formal-development-identity-20261128@1b6ccf19`（base 2c901e2）整树/launch 一律未搬运；`2c901e2..e21afef` 间 launch 与 mcp_development 已漂移（1424187/0819ee6 vs 3a3a540/b930afb），故仅定点取两件 runtime 差异。

## 合并结果
- base `3a7f6d5ff788185d139c96ecae1451e4ff5cb1f7` → result `4d9eba535c5267ab54c4981203b198888992e7a2`，tree `9e95e9ced8b1e932d2336664e3f78f6da27469c5`；`git diff 3a7f6d5f 4d9eba53` = 恰 3 文件 +142/-0，与旧候选 diff 同形；`git diff --check` 净。
- 文件与旧候选交付件逐字节同（blob 相等 + SHA256 对 REPORT-1b6ccf1 §5 核符）：
  1. `scripts/task_center_provenance_source.py` 追加 `DevelopmentExecutorMapper`（append-only，原 HostPrincipalMapper/验签/口令/轮换方法零改动）。before SHA256 `c61b07c733f48521bdc93b1ce66f0c9368958d0490270d623694254d4ba35297` → after `842fe40d5a69369a2375907b00947a083d9311ada5124930c4c6f06f013fc36c`。
  2. `scripts/task_center_development_identity_entry.py` 新 fixed entry（仅 `--anchor-public-key-file/--host-provenance-config-file` 两既有选择器→既有 `HostProvenanceSource`+受限 mapper→原 `development_main`，issuer 固定 `project-trust-root`）。SHA256 `284a6a84b5d142c17a11bf5433076ff312dfaeac69d02d1966c5ffc56dc12f6c`。
  3. `tests/test_development_formal_identity_delta.py` SHA256 `d70b24de4f81b7f5c7a89b34a01a97a92a6b56c3662c1ed4d0f9b586b189f531`。
- e21 线既有 `db_path=args.db`（entry 依赖的 development_main 现具）与 f5 `task_claim_targets` 均保留原位，未重做。

## 必要测试（按实际差异，旧14项不冒本轮）
- `test_development_formal_identity_delta`（新入口 4 例：signed developer→唯一 EXECUTOR→仅 TASK_EXECUTOR 且 OAuth principal/project 不变、错密/reviewer/错 task/不匹配 principal 零 session、source 轮换即失活、entry 只注入固定 source/mapper+原 argv）+ 同模块内真实 consumer 协议 5 例：**9/9 OK**（result-delta-plus-consumers-9.log）。
- 直接受影响旧流程重跑：`test_development_bootstrap_real_source_assembly` **4/4 OK**（provenance_source 为被改文件）；`test_development_only_bootstrap + test_handoff_launch_delta` **10/10 OK**（entry 下游装配）。
- 复用不重跑：f5 5+11+41、e21 dbpath 7+10（本 delta 与 claim/launch/dispatch 文件零交集，import 面已核）。

## 最小安装包与回退（交小维-01 经父桥串行；非本席安装）
- 包：`formal-identity-runtime-4d9eba5.tar.gz`（恰 2 runtime 文件）+ `0001-Port-…patch` + `formal-identity-port-4d9eba5.bundle`（verify OK，precise prerequisite `3a7f6d5f`）。零新配置字段、零 DB/unit/端口/凭据变更在包内。
- 装前录现场 before manifest（本线 provenance_source 若现装仍 e21 版=c61b07c7…；entry 现装不存在=新增）。
- 激活入口差异仅归安维后续决定：启动脚本选择 `task_center_development_identity_entry.py` + 两既有引用 + 去 `--test-identity-file`——本席未改任何 service/unit，未启 worker。
- 回退：还原 provenance_source.py 至 before SHA、移除 entry 文件即净；会话隔离前缀 formal: 与旧 fixture 摘要不同域，已建正式 session/OAuth/任务副作用先只读对账，git 回退不撤销数据、不删 DB。

## 边界与不主张
无部署、无 unit/ACL/凭据/启动身份变更、无新门禁/防御/签发系统/身份或权限、不伪造或复制 fixture source 登录、不触旧 FAILED、不启自主 worker（模型 worker 默认关保持）。**source 正式登记交付一件归原安维/小维ed43岗位承接**（CHECKPOINT-SOURCE-REF-2231 已列字段位置与 UNKNOWN 不填假名），不阻塞本无 secret 源码合包；两件消费接线就绪≠现场可登录——真实 ref 到达前无诚实完整激活命令，本席不冒称。GitHub 远端未核（沙箱 DNS），备份 push 由父通道续办。磁盘 delta≈<60KB。
