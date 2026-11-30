# 原小维01 / runpack2实际live delta核验

2026-11-30 22:49—22:50+08。原source B只读已终态，未签发/激活；无在途安装，同资源唯一writer。本轮只读制品/源码/服务元数据，未开DB/改WAL/旧FAILED/origin，未重装f5/e21，不碰c13消费WIP。

## 签收
result09fd5874da91a870a669b5b2fdcbef8976adc7fe / tree b8cfc2f14e5302d371921f49bf76756c5d726117。
已实读REPORT-RUNPACK2、package2 SERVICE-WIRING/RUNTIME-CONFIG/PACKAGE-MANIFEST；A-SHA256SUMS-RUNPACK2当前15行全匹配，bundle verify成功。原37项复用，不重跑90。未把旧监督service/timer绑定当任何前置，认可原service_actions→CorrectionObserver.tick既有通道。

## 新发现的精确安装阻断（不是泛等旧监督绑定）
**候选直接覆盖会删除已装RECEIVED_ALERT成果，不能按此三件原样安装。** 作者依据旧1f163eff-era推测live，实际live已叠加后续接收提醒功能：

1. scripts/task_supervisor.py：live SHA4ede7b5bad86874858df42f81ab174da24aaac93bebe986d2f4b4a228a069f5f → 候选343f1abfee829143cd97c5277f6075c499c1881adc2dcafad7c2f2661af231a0。
   actual diff329行；删除RECEIVED_ALERT_THRESHOLDS（180提醒/300介入）及received_alerts、received_alert_delivery、received_alert_status三个既有方法（live约2643起254行），并非仅补marker隔离。该前作为已装成果不可回退抹除。
2. scripts/task_supervisor_runtime.py：live SHAad4805b3a5482e71ef6288107d1cc68dd11ad725cb286eadfac7c8406000bf09 → 候选1cb52a5bbb77f4a07ddb2870a374494a9d1221378a1bc812eb3962517bbe4777。
   actual diff208行；除了新增fault_intake_recovery，还删除tick(alerts_only=False)、--alerts-only参数、received_alerts输出、CorrectionObserver.received_alerts保存及received_alert_state/count只读观测。即使作者已核runtime before SHA，此候选字节仍不保这些在位能力。
3. ADD fault_intake.py本身缺失且候选1bb9dc3d…，符合新增方向；entry可选，本机不需要，不装。

完整逐diff已存runpack2-supervisor-vs-live.diff及runpack2-runtime-vs-live.diff。本席不亲写合并业务源码；交原小开04父桥：以这两个**实际live前像**逐项保留received-alert功能、alerts-only开关与observer只读输出，叠加原fault marker隔离+register-only recovery，交精确同版组合。不可用“不能分叉文件谱系”为由覆盖现有成果；也不要求重跑旧90，仅新增差异直接回归（接收提醒/alerts-only/observer输出+合成fault贯通）。没有新增功能/门禁/防御。

## 观察flag及加载/外效边界
新鲜/proc实际：--correction-observer-interval=300（已开启），PID4058663、current1796048884-tc-launch-dbpath-e21afef，原carrier lock无holder。不是flag未开，不需加timer/account/unit/新端口；修复后若实际安装会需原TC服务加载新runtime（当前常驻import），不触Gateway，不改unit/config，仅必要原服务加载。

新增recovery会全ledger扫描既存DEVELOPMENT_EXECUTION durable receipt而非仅新合成任务；一旦实际激活，可能给旧FAILED来源登记故障子ticket/marker/refs（不重放execute，但确有canonical写）。因此“register-only”不等于零现场写。当前限定只做原授权隔离合成最小链，不能为看nonzero receipt_reconciled主动回放旧FAILED，也不在未核该自然恢复写面时用重启验证代替隔离验。
这不是新增开关需求：沿原合成隔离测试先验最小链；真实载入的既存receipt恢复范围须如实交父确认，不新造过滤门禁或第二队列。

## 当前结论/下一同号检查点
制品核验通过；**安装/运行加载/隔离新delta贯通/独验均NOT_RUN**，因上述明确两个文件会回归已装成果。没有真实安装首错、没有发生stop/swap/rollback，不报安装成功。正式业务保持未验。
下一动作是作者原scope最小合并交付，不再找监督绑定、不重构、不等source新身份、不重投旧单。候选合并后本席沿原carrier DRY与实际manifest前像复核、备份旧release/配置/DB存在者及WAL，按授权仅必要安装加载；代码回退只恢复release，不删已有故障ticket/marker历史，不恢复旧DB覆盖新事实。

原两防回归MD与开发9.3沿原会话已实读；模型openai/gpt-6.1-sol。GitHub沿原项目分支追加本次制品+安全diff/回执，保e59b597e/3a7f6d5/1c42a2db，远端证据见GITHUB-RUNPACK2-BACKUP.json。不把bundle本地verify算已备份成功。
