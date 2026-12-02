# Owner05:27 调度优先验收：实际执行与未完成
开始2026-12-03 05:28:29+08；首工具原通道规则/当前tests及runpack3回执。原task tc-real-development-20261123-4d99c26f2b07，原安维会话82b604dc继续，无新Agent/业务task。结束时所有工具终态，无在途测试。

## 正式发布/加载映射
本轮定点列/opt/xuanjun-task-center-test根现有安装state清单，包括binding-verify、launch-dbpath、claim-targets、canonical-backend等。普通身份读取这些state均EACCES：保留原错，不换身份读取受拒文件，不以test目录冒正式发行清单。
当前唯一已证unit仍xuanjun-task-center-test：正式入口受控ref/正式实例/正式同版源码-制品-配置-加载摘要及对应rollback引用**NOT_VERIFIED**。历史0af65ba与11/25不采用，管理后台插件完全排除。磁盘d3不冒运行f5，旧test instance不冒正式发布。
有据责任：本席repair-installer01承接原TC配置/安装保管，MIGRATION §5—6；当前正式发布记录或正式未发布的权威结论，以及其可读ledger/ref未在本次可查清单取得。不能据此转派未知“正式发布人”。main需沿原现行登记交付可读正式release/load/rollback引用；如仍本岗持有，应给原维护入口允许的该记录只读面，而非重索项目授权或扩大权限。本轮不自行chmod/sudo换身份或盲重启以造正式映射。
源码/制品当前d3只用于隔离固定底座：PIN.json含源release完整路径和206个scripts/tests SHA256，未修改原树。原正式身份缺件不作为这次合成技术测试前置。

## 隔离技术首单：已尝试但未跑成
现有同版d3 scripts/tests复制到本目录release，固定hash；未复制正式DB/配置/凭据。选原现成3个精准test，不跑全量85：
1. RegisteredDispatchTests.test_real_ledger_assignment_queue_worker_result_and_exactly_once：意图隔离赋岗→派单→worker→ledger读回→恰好一次。
2. RecoveryTests.test_original_result_recovery_independent_reviews_then_accept：意图既存隔离结果→review关联→受控恢复。
3. RecoveryTests.test_accept_repeat_requires_real_audit_and_keeps_request_attempt：意图重复accept幂等、attempt保持1。
替身逐项标注：TestTenantAuthority/TestOnlyExecutor不是真实Agent/正式权限；LocalProviderBoundary/LocalFixture不是真模型；qa/security/acceptor是隔离角色替身，不是独立真实同事。不能把这三项拼成真实接单首单。
首次使用/usr/bin/python3.11在import即失败：ModuleNotFoundError: No module named cryptography，3 loader errors，0业务测试实际执行。原始TECHNICAL.log留存。
随后只读systemctl ExecStart提取原解释器ref=/opt/tc-authority-venv/bin/python，不打印其余启动值；沿原解释器试一次，**exit126 Permission denied**，TECHNICAL-SERVICE-PYTHON.log留存。按Owner现入口拒绝即停，未sudo/换UID/ACL/新venv/安装cryptography或复制保护依赖绕过。

| 验收项 | 结果 |
|---|---|
| 固定同版脚本/测试、临时隔离目录、hash | DONE 206文件 |
| 派单→隔离worker→结果读回 | NOT_RUN import/解释器阻断 |
| 真实隔离Agent接单 | NOT_RUN；所选路径也只含替身 |
| 同一任务关联协助 | NOT_RUN；角色审查替身不冒真实协助 |
| 可控恢复不重复 | NOT_RUN |
| 单一run/task完整日志关联 | 未生成业务task/request；只有本轮工具run日志，不伪造ID |

第一技术失败为安维本席选用系统解释器缺依赖；第二为原服务解释器执行权限拒绝。由原安装维护岗（本席）负责持有原合法隔离runner/解释器可调用回执后续办，不责怪开发代码，不重写业务、不把模型拒绝当业务失败。当前缺合法可执行runner引用，不能绕过此拒绝。没有任何测试PASS可报。
本轮原目录广find过宽，已终止自有dawn-wharf定位进程；没有安装/测试进程残留。未触线上canonical、旧FAILED、正式DB/WAL、账号、外部发信或live服务。测试导入失败发生在fixture setUp前，未建立临时业务账本；只建隔离源码副本与日志。

## 邮箱依赖
沿EMAIL-DEPLOYMENT-MAP-0521：TC正式映射未证不等邮箱transport不存在；transporter/scope仍UNKNOWN_NOT_READ。本轮无真正注册→mailer绑定可新交原aa281，不重复唤邮箱查1428/1441。正式映射和隔离runner缺件分开，不让M1/邮箱阻塞本机技术验证。主任务OPEN。模型openai/gpt-6.1-sol。
