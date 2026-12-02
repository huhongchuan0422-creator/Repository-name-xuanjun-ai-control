# 原调度tests-only修复复验：同宿主实际组合树
开始2026-12-03 06:37:46+08；首工具实读RETEST-82B.md、source-files.sha256及交付目录，exit0。原run026f7833交付/原tc-real-development-20261123-4d99c26f2b07继续，实际测试进程lucky-daisy终态exit0，无新writer。原0530失败副本/206hash/log全部保留，本轮新目录release仅叠两tests；未动正式current/runtime/依赖/unit/配置/DB/旧FAILED，未重启live。

## 制品/基线预检
全部SHA256SUMS逐项核符、bundle verify rc0；result2b0a82ca7580506ab47fbce89e6b557fd78eed81直接parent31c8bbc58d3a6446fafa37100c1d361a9dc07a67；git diff只两tests，scripts/lock相对作者base零delta。tar仅目录tests及两正规文件，逐件对result git blob同字节。
**实际组合树差异必须传小验**：作者source-files.sha256的scripts/task_center_mcp_service.py期望0ad279caf4407f04302d5c8701ff7fe33931405cfb74ff48ff1c4c4f94f81bcc，而原已装组合d3/保留副本实际b06800f4355f28c1b9e213517ffa8010f2e5f178c065b197c20b4788ee4ac991。首次预检assert因此失败，未改runtime；差异全文mcp-service-base-difference.diff（既有finance_metadata_authority参数、读回idempotency_key）。其它清单项匹配。本轮所有scripts逐字节等原实际d3副本，不把作者源d3名称当组合release字节证明。
因此本轮通过口径是“实际组合d3脚本+作者两tests”，**不是作者精确31c8bbc完整树复验**。运行前把此差异发给main，未暗改脚本来凑hash。原业务scripts不安装/重装。

## 环境与原三条实跑
PY=/usr/bin/python3.11（3.11.13），SITE=isolated-deps-20261203-0604/site，crypto42.0.8/cffi2.0.0/pycparser2.23沿已核物复用，未重装。cwd=本目录release，PYTHONDONTWRITEBYTECODE=1，PYTHONPATH=$SITE:scripts:tests。
1. $PY -m unittest test_registered_dispatch.RegisteredDispatchTests.test_real_ledger_assignment_queue_worker_result_and_exactly_once -v：exit0，1/1，0.563s。
2. $PY -m unittest test_registered_dispatch -v：exit0，18/18，12.184s。
3. $PY -m unittest test_registered_dispatch_same_task.SameTaskTrace.test_http_dispatch_same_request_terminal_recovery_and_readback -v：exit0，1/1，2.057s。
分进程原命令，无额外功能门禁；另两恢复原case已过按原要求复用未重跑。完整argv/exit在RUNS.json，stdout/stderr在command-1/2/3.log，实际全树hash在TESTED-TREE.json。

## 同一任务trace（不是拼分库测试）
trace.json：同task demo-b/attempt-b/request4241d7be…/candidatebfbba659…；HTTP_ROLE_ASSIGNED→HTTP_QUEUE_ADMITTED→ISOLATED_PROVIDER_RECEIVED_ORIGINAL_REFERENCE→HTTP_RESULT_READBACK_SUCCEEDED→SAME_TASK_TERMINAL_CHECKPOINT_INTERRUPTION→SAME_CANDIDATE_CONTROLLED_RECOVERY_NO_REEXECUTION→INDEPENDENT_SQLITE_READBACK。
contract_field_matches十项全true，provider_calls=1、request.attempts=1、terminal_events=1、releases=1，request SUCCEEDED/candidate ACCEPTED/task SUCCESS+REVOKED，artifact_sha256 d373fdab7cdced52f1a9424335294ab4d0a94da7bd8a1d53aa579f1ea2de180f一致。
真实HTTP/guarded worker/SQLite/中断恢复与独立连接读回均运行；Provider/身份/审核角色仍TEST_ONLY替身，real_agent=false/formal_identity=false/formal_acceptance=false。不得说正式绑定/Agent首动作已通。

## 交原小验及下一真实首动作
现可交main→原小验，对同版两tests及本实际组合树独立复验，须保留上述MCP service基线差异供其核对；本席不宣布独审通过。下一真实Agent首动作仍需原合法适配器/controller调用入口与本人可用权限/原任务作用域/当前有效binding的受控ref，先核现有交付再执行，不能用替身或新造grant替代。
GitHub沿原分支正常双亲merge作者result+当前ops tip，保所有ops/WIP，不改开发工作树/分支、不强推；作者DNS失败不重试作者出口。制品与本轮实证备份范围及remote readback见BACKUP.json。
主任务未正式验收，正式source与真人Agent链独列未完。实际模型openai/gpt-6.1-sol。
