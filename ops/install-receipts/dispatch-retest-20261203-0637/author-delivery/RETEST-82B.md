# 原82b隔离副本复验（不改现场）

只接收 tests-only-2b0a82c.tar.gz 两件测试；源base=31c8bbc，业务scripts与已装d3逐字节不变。先保留原206hash副本及这两目标before（新增文件原不存在），核source-files.sha256。不要把业务runtime再安装一遍。

使用已修同宿主现有解释器与隔离site（原路径，不安装依赖）。下列命令cwd=原获准隔离源码副本；PY/SITE由原82b已知的06:07现物赋值，不把凭据放参数：

    export PYTHONDONTWRITEBYTECODE=1
    export PYTHONPATH="$SITE:scripts:tests"
    "$PY" -m unittest test_registered_dispatch.RegisteredDispatchTests.test_real_ledger_assignment_queue_worker_result_and_exactly_once -v
    "$PY" -m unittest test_registered_dispatch -v
    "$PY" -m unittest test_registered_dispatch_same_task.SameTaskTrace.test_http_dispatch_same_request_terminal_recovery_and_readback -v

原D3-RETEST的另外两例已过，沿原完整argv复用/按实际影响复验；本席未见该argv，不杜撰它们的名字。本地另有分进程最小佐证（不可当同一贯通）：

    "$PY" -m unittest test_result_recovery.RecoveryTests.test_prepare_is_idempotent_and_does_not_issue_authority -v
    "$PY" -m unittest test_handoff_attempt_delta.HandoffAttemptDelta.test_complete_chain_cannot_mix_attempts -v

same_task测试本身为同一个ledger/task/attempt/request/candidate，含真实loopback HTTP+原后台guarded scheduler，并中断恢复一次、重复accept一次再独立SQLite读回；不需要外部网络/付费模型。它的Provider是明确替身，TEST_ONLY身份/审核角色是合成fixture；原任务号只作为协助输入引用。真实Agent OAuth接单/首动作不在此test已过口径中，需由原已通controller入口接原合法适配器后另回同号证据，小验原窗口独立验收。

回退：仅将隔离副本test_registered_dispatch.py恢复before；新增same_task.py停止使用（移出隔离测试选择即可）。不动任何现场数据/current/unit/配置/凭据/旧FAILED。原失败log与本轮log均保留。
