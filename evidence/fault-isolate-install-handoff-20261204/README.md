# 18936b0 / dd36a927 原维护接装交件

Owner19:35授权：原智能排障单，维护原82b已核原表签收上述引用。main沿该已核原会话交付；本席没有完整session/send接口，不猜完整ID、不新开安装writer。源码核19:42:30+08原HEAD1b28dd081e10c50d69e0f67a30bb8df935d20bff、tracked clean，仅开发交件；维护现场在途/目标权限由该原writer核。实际操作编号由维护记录并回main，开发未执行现场，不能代发操作号。

## 第一实际步骤（维护）
在18936b0/dd36a927原任务接件里登记实际操作编号、已准非客户隔离目标release/scripts/原carrier及当前writer/在途。复用已有隔离目标则不另起服务/端口。先保存三目标文件实际前像SHA和缺失状态、原release/manifest/加载入口；确认不是生产/客户账本。本包夹具不接收既有DB路径，只创建全新私有目录下的synthetic.sqlite。

## 最小同版组合与落机
CONTENT-MANIFEST.json逐文件绑定完整source commit/SHA：
- fault_intake.py来自1b28/1ff；5cceb648f30fafd7b6efee01c7c3fcf8ff8ef0ff20cbdc917126e895dbf97798。
- supervisor来自677；b94430160906565219cba11160a5d839fbc0c77f0ef8fa249ab4e92381a03849。
- runtime来自677；bda07b0b662d5d59b91a874b50506f667557a922062bbb295d967336f8445d24。
后两件保原接收提醒/alerts-only，不用portable HEAD两旧文件替代。此为明确组合版本，不冒与旧package3 manifest同摘要；新fault模块原1bb前缀未改，仅追加12/12已验的规划/执行接口。

维护沿原隔离发布carrier将payload/scripts三件叠到该隔离完整release；保该release内已有task_center_app及其它同版文件，不用三文件目录假冒完整app。若当前隔离目标已叠后续改动，不盲覆盖，按真实前像仅合并原fault接点并保后来成果，再回明确新摘要/必要delta，开发可沿原任务补差。不要直接apply旧0003。

依赖：/usr/bin/python3.11、标准库、原完整TC app的已有依赖。不pip/不系统包安装、不读凭据、不新unit/timer/端口。维护用原发布工具按实际三件SHA更新原release manifest，不能用旧package3 15项sums冒新组合。沿原已准TC隔离加载入口必要加载一次（如目标驻留模块需重载），回实际加载命令/exit和模块来源，不改Gateway、不把尚未执行写成已加载。

真实接点：原task_center_app.TaskCenterHTTPServer.service_actions（源码1b28第57行）→CorrectionObserver.tick→677 runtime第298行fault_intake_recovery→原reconcile_intake_pending/reconcile_native_receipts→Supervisor.register→FAULT_REMEDIATION ticket/marker/refs。只ADD模块不等observer已接通。新多点API的原受控修复回调未自动接入现场，这次marker恢复夹具不冒已执行自动修复。

## 单次合成故障触发与回读（由维护在该隔离目标执行）
不重跑12/12/旧8套。下面是一笔本次落机组合的独立验收操作，不是生产故障、真实来源或生产claim：

```sh
/usr/bin/python3.11 -B "$PACKAGE/isolated-observer-acceptance-20261204.py" \
  --scripts "$ISOLATED_RELEASE/scripts" \
  --workdir "$EXISTING_PRIVATE_OPERATIONS_PARENT/new-fault-operation-dir" \
  --operation-ref "$ACTUAL_MAINTENANCE_OPERATION_REF"
```

四个变量由维护用本次原操作真实引用填入，不让Owner发生产资料。workdir必须尚不存在，父目录用原已有私有操作目录；重试前先保receipt及可能外效，不复用原账本/盲重投。夹具没有既有DB参数，创建新合成READY origin，原mark_intake_pending登记EXECUTION_UNKNOWN marker，不claim、不伪造真实失败/授权。原完整app导入依赖若拒绝，原样保首错类型/原入口错误ref交main，不借安装包绕权限。

夹具导入落机模块，记录实际__file__/SHA；用真实TaskCenterHTTPServer.service_actions方法驱动真实observer（不替换方法，不开HTTP端口）。这是隔离进程内原方法调用，synthetic cadence控制两拍，不是驻留服务器/端到端HTTP证明。需驻留加载验证的部分由维护另附原服务加载回执；不可混称。

读取workdir/receipt.json：首拍reconciled=1；新故障ticket阶段FAULT_REMEDIATION、next_action=RECONCILE_EFFECT_ONLY、refs_count=1、pending marker闭环；第二模拟周期reconciled/receipt_reconciled=0、事实及origin不变。记录同一fault_id及原task/attempt。origin未claim、claim_authentication_proven=false；不把它变成真实来源认证。不执行修复回调/真实子进程，不以fixture_result=PASSED当整链PASS。

## 回退与回退复验（同一维护操作）
保留上述合成账本/receipt为操作证据，不删除fault历史/用旧DB覆盖。按第一步原release/文件前像恢复三件及原manifest；原来缺fault模块则恢复缺失状态。沿原隔离加载入口必要加载，回实际命令/exit，逐件读回前像SHA/缺失状态与原服务最小可用回执。不要在回退到本来缺组件的代码后重跑seed制造第二张故障单；代码回退与已有合成事实分开。

操作回件必须含：实际操作编号、18936b0/dd36a927签收关联、目标非客户隔离scope、前后模块SHA/manifest、真实加载结果、夹具exit及receipt ref、回退结果/回退后前像读回、尚未执行原因和整链状态。任一环未做写NOT_RUN，任一外效未知先沿原lookup对账；不自动重装、不回放旧FAILED。resident_service_test=false及whole_chain未验字段不得手改成已验，维护另用真实回执证明相应范围。

## 开发已做与未做
仅复制固定blob/编写单次维护夹具，AST语法及逐件SHA核对通过；未运行夹具、未重跑12/12，未现场安装/加载/回退。12/12旧证据保留原evidence/fault-repair-execution-20261204。当前源码无需为了缺安装而重写；现场由原维护writer执行，缺目标/权限只向main回第一具体入口ref缺件。GitHub原1b28是否收到仍待main既有网络核证，本交件新增材料尚未远端确认，不冒本地包为远端成功。
