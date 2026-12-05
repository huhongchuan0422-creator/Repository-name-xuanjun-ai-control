# 原28d status投影events列名定点修复（未安装）

原task tc-real-development-20261123-4d99c26f2b07/attempt-cc32943dd2a0200d825c19e3b90fd4e1，原c30f唯一writer、原branch candidate/tc-producer-ledger-merge-20261117，base28d66b20523fd2e2b0f95327f5ce8e2feb525514，首工具tracked clean。
父回原82b13:40:51已装28d、PID1070649/health-ready200，非本席现场访问。首原EXECUTOR读回摘要VALID/RUNNING而证据UNAVAILABLE/CANONICAL_RECEIPT_STORAGE_UNAVAILABLE；原维护内存同版schema已定位no such column: created_at。属于本开发列名错误+旧fixture造列漏检，不是token/OAuth、不是双receipt已取得。原公开失败继续保留，不回写PASS。

## 唯一运行修正
scripts/task_center_development_receipt_readback.py：ORDER BY created_at DESC,event_id DESC LIMIT 1 → ORDER BY observed_at DESC,event_id DESC LIMIT 1。
精确before b57cc0957d6916afb6399c40eac4e6a7870ca15c962b03ba3bd4c319a8771ed5；after4a7b8d2f3e4aa50919f8099224fd2476681504ce1bfb4dd4c5598ad9e2f52110。
assert字节级比较仅这一个时间列名替换。event_id次序/LIMIT1、task/attempt/原角色scope、各事件/hash/plan/result/9receipt6detail10checks均未动。app诊断eeac与development d013保持28d，旧deploy/tc-mcp-rejection-diagnostics-20261205冻结件和包580ad6保留原字节，不修改历史manifest冒新after。

## 只新增真实schema回归，不重复旧8+6/10
原test_status_canonical_receipt_delta.setUp已去掉手写events(created_at)假schema，改从同版Supervisor._v3_schema_statements提取events原DDL，插入8列原记录含evidence_kind；fixture显式加载当前源码reader，避免从历史冻结件导入旧实现。旧6个测试断言/业务范围未改且本轮不重跑。
新tests/test_status_events_schema_delta.py仅一个测试，exit0/0.011s：
- PRAGMA表列与原PERSISTENT_COLUMNS['events']逐项全等，含observed_at且不含created_at；无手写events列。
- 读取base28d原projector，在同schema合成SQLite复现no such column: created_at，旧wrapper复现CANONICAL_RECEIPT_STORAGE_UNAVAILABLE。
- 修后真实原handler→DevelopmentHost→新projector得到AVAILABLE，原VALID/RUNNING及9+6/10字段兼容；query_only下请求总变更0、SQL全SELECT，并断言observed_at DESC,event_id DESC LIMIT1。
仅复用旧fixture初始化/请求工具，不执行旧6方法，无runner/业务/网络/现场保护库/状态重放；原8、6、正式10项证据复用。系统Python3.11+既有vendor46.0.3比较依赖，不冒现场通过或新独审PASS。

## 原82b安装与回退
仅替换这一个reader模块。安装当刻核原唯一writer/实际current及before SHA；匹配before才用runtime-only.patch，已有after不重复，未知hash先精确diff不覆盖。不动app/development/配置/ACL/服务身份/端口/鉴权/新RPC；原维护沿现有授权加载入口处理服务重载，记录实际磁盘/加载版本，不由作者部署。
包内recovery-before/scripts/task_center_development_receipt_readback.py为base28d原件，真正现场回退以本次安装当刻保存前像为准，只源码此件及原维护加载，不删ledger/events/回执/OAuth/session，不重放execution/已拒POST，不改旧FAIL/UNKNOWN。
endpoint仍原POST /mcp task_development_status，仅task_id/attempt_id；实际45c50双receipt由原服务按父原授权读回，本席不发请求/不代角色签审。此交件不是ACCEPTOR/EXECUTOR真实读取完成或正式PASS。
