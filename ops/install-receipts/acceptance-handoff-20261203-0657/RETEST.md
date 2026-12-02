# 原小验719cd54b同任务接件及复验说明
源维护run97352dc1-4b62-4936-88af-b4d825569df3终态保留，本交件不重跑。原493补交工作，不新业务单。
先本人核tar完整SHA、MANIFEST.json完整SHA、每项sha/size及tar精确成员集，再报告可读性/签收时间。投放端校验不代本人验hash，不宣称独验已启动。
源为原实际组合d3 scripts+作者2b0a82c两tests，不是纯31c8bbc。MCP service实际完整SHA b06800f4355f28c1b9e213517ffa8010f2e5f178c065b197c20b4788ee4ac991；作者base为0ad279caf4407f04302d5c8701ff7fe33931405cfb74ff48ff1c4c4f94f81bcc。差异见evidence diff，勿覆盖为作者base。完整实际tree在evidence/TESTED-TREE.json。
白名单为该已测树207件scripts/tests源码（199py/7sh/1cjs，shell只是冻结源不执行）及指定脱敏证据/本说明/非秘密lock。无env/DB/客户/凭据/私有deps或轮包；无须安装runtime/改live/WIP/重启/正式DB/旧FAILED/外发。
依赖约束：CPython3.11/Linux x86_64，源3.11.13、SOABI cpython-311-x86_64-linux-gnu；cryptography42.0.8锁定，传递版本cffi2.0.0/pycparser2.23。未附私有依赖，小验在其原获准环境先核版本及真实import，不能使用安维宿主SITE路径，不改挂载/ACL。缺依赖按原合法隔离流程处理。
经本人核包签收后，在既有合法执行入口解压至本工作区隔离目录；cwd release，PYTHONDONTWRITEBYTECODE=1，PYTHONPATH=$SITE:scripts:tests（SITE仅本岗合法现物，如不需要可省）；PY为本岗获准同ABI解释器。原三命令分进程：
$PY -m unittest test_registered_dispatch.RegisteredDispatchTests.test_real_ledger_assignment_queue_worker_result_and_exactly_once -v
$PY -m unittest test_registered_dispatch -v
$PY -m unittest test_registered_dispatch_same_task.SameTaskTrace.test_http_dispatch_same_request_terminal_recovery_and_readback -v
预期1/1、18/18、1/1；calls/attempt/terminal/release各1，request SUCCEEDED/candidate ACCEPTED/task SUCCESS+REVOKED。身份/Provider/审查角色替身，real_agent/formal_identity/formal_acceptance=false，不冒正式Agent绑定。
原维护log不是本人独验；先签收后沿原719会话独验，不另派业务单/不重投旧单。文件工具若仍拒绝停止回官方通道缺件，不能变挂载权限或换手段绕拒绝。
OAuth本人路线沿main已向原会话给的官方只读回执分层记录，本包不代OAuth证据。
