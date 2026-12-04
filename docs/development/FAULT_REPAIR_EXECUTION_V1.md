# 原智能排障组件：多点规划/执行增量

来源：Owner om_x100b7e174eb7648cb09546744d92e96。修改原 `fault_intake.py`，不另造skill/调度中心；原登记/claim/observer/恢复8测不改，未加载现场。

## 实际步骤与接口
1. 原故障任务负责人据同次证据列多点：id、executor_role、resources（实际配置/状态冲突键）、depends_on（实际响应依赖）。独立点不共享伪造的全局“排障锁”。不等待唯一根因。
2. 调用 `plan_fault_repairs(items)`：返回execution_order波次、每项order/dependency_group/depends_on/executor_role。共享资源串行，显式依赖先满足，独立点同波并行；依赖缺项只将对应分支标UNRESOLVED_DEPENDENCY，不阻其他分支。
3. 已在原授权且可回退：用原执行入口回调 `execute_fault_repairs(items, handlers, chain_retest=..., max_workers=2)`。handlers[id]仅调用原有apply/retest/reconcile/rollback，不执行任意输入shell，不增权限。authorized是上游原授权范围的投影，不是新授权；回调仍须平台允许。read_only诊断不需回退，写改动沿原rollback_ref/rollback回调。默认两路短生命周期线程，仅本次函数调用，不新增常驻线程/service/timer/队列；各线程不得共用SQLite Supervisor连接或跨Writer写他人服务。
4. 每改一点立即retest原路径。失败只阻其真实依赖；独立分支继续。apply异常或status缺失记UNKNOWN（只存异常类型，不导出可能含秘密的错误正文），先reconcile原lookup；仍未知就RECONCILE_EFFECT_ONLY，不盲重投或回退；共享资源下一点等同次对账，独立资源继续。回调返回status=PASSED/FAILED/UNKNOWN，changed表示已知是否改变实际状态，evidence_ref只给脱敏受保护引用。reconcile必须据原实际读回返回changed，不能猜测。
5. 已知改动失败或原路径复测失败，沿原rollback回退；回退后仍沿原路径复测。回退成功不把修复结果改为成功；回退UNKNOWN标需对账，不后续盲写。旧DB/故障历史不回滚覆盖，具体回退范围由原执行岗提供。
6. 已完成动作以observed_result引用原实证，决不重apply/reload。未授权、原入口未交、依赖未通过分别输出NOT_RUN及准确原因，不增加签收/审查/重装前置。已观察UNKNOWN由原保管岗原lookup定位后更新证据，本组件不会私自重放它。
7. 所有点已通过且原整链chain_retest实际通过才overall=PASSED；没有整链回调或任一点未完成均NOT_ACCEPTED。每项都有chain_retest字段。回放与单测的PASSED只指组件规则，不冒现场验收。

## 原调用示例（API，不安装到现场）

```python
from fault_intake import execute_fault_repairs
report = execute_fault_repairs(
    [{'id': 'point-A', 'executor_role': '原执行岗',
      'resources': ['实际配置域A'], 'depends_on': [],
      'authorized': True, 'rollback_ref': '原已核前像ref'}],
    {'point-A': {'apply': original_authorized_change,
                 'retest': original_path_readback,
                 'reconcile': original_effect_lookup,
                 'rollback': original_authorized_rollback}},
    chain_retest=original_full_chain_readback)
```

这里只消费原入口，不签新授权/claim，不自动安装，不调用Gateway/正式库。定位角色未知就UNKNOWN并保原任务负责人，不编完整会话。执行方不能用一个authorized=True替代实际权限。缺真实sample只阻那个来源读取分支，不作为本开发前置。

## 两真实原单的脱敏证据回放（非现场新动作）

输入：`tests/fixtures/fault_repair_owner_cases_20261204.json`。仅来自本次Owner转交的元数据，未独立请求现场/读取秘密。用相同组件、空handlers投影：不产生HTTP、安装、claim、授权或现场回退。

- 12:13更新：你呼我为11:40宿主真实HTTP200及同ID接收停止已证；egress原网络仍未修。宿主接收链成功不等egress修复，不再把两条网络范围混为一谈。生效VHOST/upstream具体配置若未核仍记UNKNOWN，不撤销已取得的宿主实证、不追加其为开发完成前置。现场由原330cef/发布岗负责，本组件不新请求。
- MCP原82b a520 10:57加载及health/ready200继续复用，不重装；最新原probe证据是30秒超时、无内部阶段，不能再将其归因OAuth、401或过期。ClaimHost/绑定/tools-list仍未证，后续依据实际阶段响应串行定位，不从静态类名或历史项ID猜根因。fixture保留mcp-oauth-probe旧ID仅为历史兼容，不表示已定位OAuth。
- 两单互不依赖。开发交付COMPLETED；现场部署与真实来源验收仍未完成，两单整链不报PASS。原REPAIR-OWNER-CASES-OUTPUT-20261204.json仅是11:21旧输入回放的不可改历史，不作为12:13最新现场结论；本次只更新元数据/文档，未重新回放或重跑12/旧8测试。

## 复测/恢复

新增定向单测 `tests/test_fault_repair_execution_delta.py`；仅跑本次delta，不重跑旧8/8。隔离例覆盖真正并行barrier、共享串行/依赖、失败不阻独立分支、UNKNOWN对账、失败改动原路径复测/回退/再测、回退未知、已加载不重复、整链未验不得PASS。原函数前缀保持不变可逐字核；新组件源摘要变化不得拿旧fault_intake.py摘要冒现场版本。

开发回退：对本次提交做revert，保其他WIP/旧功能/故障历史；仅退新增API/文档/测试，不回退数据库，不代现场加载。现场需要这项能力时由原安装维护/独验按同版制品原授权加载验证，当前开发提交不冒安装完成。
