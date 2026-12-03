# 原调度worker结果提交时租约/授权一致性最小修复（未安装）

## 双基线与文件边界
原源码工作分支candidate/tc-producer-ledger-merge-20261117，base49e5e39a9d42bcf6825d1d305fa22dc242dc8a46（prepare-only成果保留）。现场固定model_orchestration.py前像SHA734a588d0a508df078bfb369fc31202dd575fc091ce6506e53a26bba25ee844e；它不是本地旧scripts/model_orchestration.py，故本目录保实际前像上的单件候选，不以本地旧源码覆盖六件现场后继成果。
另外两固定依赖原样：task_center_mcp_service.py b06800f4355f28c1b9e213517ffa8010f2e5f178c065b197c20b4788ee4ac991；task_center_mcp.py 2145b82b4c9b5f4a2f885a5d548b9f981c7754978a0c96ce1a4cc5e566d4d4b3。完整现场Git commit未证明，不编造。

## 已复现的实因
先固定前像离线跑新late_expiry反例：provider1、call记录1、返回时task租约已过期（worker请求lease尚未过期），旧_finish仍SUCCEEDED、result_json有值、usage写1。base-reproduction.log exit1及late_expiry-base.json保留。
旧_finish用调用前now，只做RUNNING/worker/attempt CAS，没有结果事务中的当前任务租约/授权代次复核。

## 必要修改（不新增授权/关闭系统）
只改ModelScheduler._finish及原run_once三处向其传MCP准入复核标记：
1 在原BEGIN IMMEDIATE结果事务下按原request/worker/attempt重读请求lease及task当前attempt/authority/有效期/caller/fence/epoch。
2 MCP请求复用原self.admission.check，原caller/签名/角色/合同/连接守卫代码零改；direct请求不强加MCP合同。
3 用provider返回后的self.clock()核请求lease、当前task租约与原请求writer snapshot有效期，以及caller/fence/epoch一致；通过才执行原UPDATE/usage/reservation/circuit提交，时间戳也用返回时刻。
4 不符合时return False，沿原run_once返回UNKNOWN/LATE_WORKER_RESULT_REJECTED；不新增HOLD、不关闭全局、不给成功、不自动重调provider、不删调用/审计/原reservation。

拒绝场景的DB请求保持已提交RUNNING/attempt1、call记录1、reservation ACTIVE，未写result_json/usage；worker返回UNKNOWN不等DB已被改为UNKNOWN。保留未知外效由原既有对账/租约回收路径处理。本轮不调用这些恢复路径，不代旧请求重投/清理，不将provider1冒无调用。

## 离线新增测试与证据边界
新test_worker_result_lease_delta仅4例：晚过期、有效返回、epoch执行中变化、原host权限执行中撤销。各使用fresh合成DB+原注册生成逻辑、同一验证fixture context入队及worker、纯本地provider；每例仅1 provider调用，call_records1/旧审计行内容保留。有效结果SUCCEEDED且usage1/返回时间戳；3负例不成功回写，晚过期reservation原记录ACTIVE保留。无listener/真实模型/网络，resume_called=false，旧HOLD/DB完全未读。
原wrong caller与准入前过期对照仅复用82b WORKER-RESULT-COVERAGE/worker-result-0435已有结果，不重复全跑；旧6测和49e5 prepare测试均不重跑。固定源码与测试副本隔离，49e5只复用prepare_only避免任何server。比较依赖沿原仓已有46.0.3/系统Python3.11，不安装、不冒42.0.8锁验收。

## 原82b最小安装/独立复核（方案，开发未执行）
- 固定获准release/scripts/model_orchestration.py before SHA必须734a全文；先保存该单件前像/原release与加载映射。若现场字节变化，先定点比对，不把六后继文件回滚为本地版本。不用current泛指代替实际路径。
- 仅应用本件exact-before.patch或对应after文件，核after SHA；其余两个固定mcp依赖、其它5份现场后继源码、49e5准备输入/工具/测试、WIP/DB/回执全部保持。不改unit/ACL/身份、不开端口，不触现服务/Gateway。
- 原82b在其新隔离固定runtime副本复核同一晚过期反例和必要直接回归；provider纯合成，仅fresh DB，不接旧HOLD/DB、不resume/不发真实任务。回报before/after、同一caller fixture、有效lease成功/晚过期拒绝、provider1/call1/审计保留/无成功result，明确运行返回状态和DB状态。
- 回退仅恢复单件734a前像；不回退整d304/六后继/49e5，不删DB/WAL、调用记录或审计，不重投旧过期请求。现场加载/安装/实际任务验收仍归原82b/独立验收，源码包存在不等已加载。

参考resume描述未作为现场接口证明；本修复既不调用也不修改resume/任何旧恢复记录。未扩展授权，未做与本故障无关门禁，未发布/安装。
