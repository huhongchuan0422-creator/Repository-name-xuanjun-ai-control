# 原安维本人：runpack3只读同版对账

## 首步/可读性
2026-12-03 04:32:40+08本人已实际ls原交付目录、读pending ref/交付commit并取现场两文件完整SHA。
原目录workspace-developer/deliveries/fault-self-healing-v1-runpack-20261130可读，runpack3 report/package3/0003/bundle/tar/85log及作者apply-check均在；refs/pending-backup/fault-runpack3-6770a98实际指向交付7eafd092277eb5f9fb5924f84b47fff9717d41a0（不是源码677本身），交付parent2ac473f7。源码6770a98e6c85f83dc19640e3c712349b3e48c890独立在bundle可恢复。
A-SHA256SUMS-RUNPACK3当前15项全符，tar每个文件与package3逐字节同，三必要payload均与677commit blob同；旧85通过复用，未重跑。

## 当前live与新组合（不是再次拒旧包）
current1796236890-tc-binding-verify-d3d5c69，未改。
- supervisor完整before 4ede7b5bad86874858df42f81ab174da24aaac93bebe986d2f4b4a228a069f5f → package3 b94430160906565219cba11160a5d839fbc0c77f0ef8fa249ab4e92381a03849。
  实际diff **0删除/+27行**；received_alerts/received_alert_delivery/received_alert_status三方法源码段逐字节相同，180/300阈值AST完全同。现有方法无移除；仅due_outbox/outbox_result新增fault控制marker分支，同时保留RECEIVED_ALERT原排除/守卫。
- runtime完整before ad4805b3a5482e71ef6288107d1cc68dd11ad725cb286eadfac7c8406000bf09 → package3 bda07b0b662d5d59b91a874b50506f667557a922062bbb295d967336f8445d24。
  实际diff **1删除/+78行**，唯一删除为CorrectionObserver旧“no DB writes”docstring，由诚实的新增register-only说明替换；不是业务删除。global tick(alerts_only)参数、CLI --alerts-only、self.received_alerts、received_alert_state/count及原评估代码均保留true。新增fault_intake_recovery，tick/observer叠恢复拍。
- fault_intake.py live absent=true，ADD1bb9dc3dd2a715dbce504355584c55f7f5da75f3170b2c81106a276d9a2f6250正确；entry optional，本机不必安装。
因此runpack2“删除接收提醒”阻断已在这套实际payload上解除，不能再沿用旧拒包结论。作者“runtime零删除/+69”的数值口径不等本次逐行diff；本轮具体删除只是docstring，不据计数差异发明功能缺陷。
本席初版静态采集器以名字建表将global tick与class tick重名覆盖，误报alerts_only=false；已定点改为模块顶层tick核对，最终true，证据脚本和结果保存，不能引用初版false。

## 0003与隔离最小链适用性
作者0003是09fd587→677的源码patch，作者apply-check在09fd已rc0；它不是针对现live composite字节。04:34:31本席只在deliveries新建两文件live副本做git apply --check，rc1：supervisor:22/runtime:135上下文不符（stderr完整保留），未写副本payload或现场。**不可把0003直接apply到live**；不是677冻结payload不可安装。
下一隔离最小链应从677 bundle精确复原同版代码+所需tests，或在完整当前live隔离副本按manifest叠2MOD+1ADD，再用合成临时账本/receipt验证；不能仅拿package3中preserved提醒测试当全链测试，也不能将作者09fd applycheck冒当前live演练。本轮仅只读预检，未执行新的测试/建合成故障ticket，不重跑85。
现有observer300已开，未来真实加载新runtime的首拍会扫描既存durable FAILED receipt并登记ticket/marker/refs。仍必须原单确认这类既存receipt自然恢复写入范围；不回放旧FAILED、不临时加过滤/queue/gate。当前不安装、不重启、不激活、不碰DB/WAL/旧事件，独立于TC正式source补件，不互相卡住。

## 原远端覆盖与本次增量
04:34:31通过GitHub API核原branch tip8725562663bbcfdc64dd94e5be22f159470da305。其本地同hash对象可核：7eafd不是其祖先；检查交付commit的10个**精确路径**，当前tip均无相同blob。因此只断言这份交付未被该tip精确覆盖，不断言全GitHub绝无同包。
沿原备份scope正常合并交付7eafd到当前tip、保所有d3源码及ops后追加本回执/静态对账JSON/两diff；无需改开发工作树/本地branch，无强推。源码677作为交付内bundle已远端备份，不将它合入当前业务scripts冒实际部署。最终双亲merge及remote readback见GITHUB-RUNPACK3-PREFLIGHT-20261203.json。

## 结论/下一原检查点
可读制品签收、实际前像匹配及提醒功能保留核验通过；纯磁盘前像意义下2MOD+1ADD有据可准备下一隔离演练。实际安装/加载/业务/非作者独验均NOT_RUN。真实恢复副作用范围待原单确认，不以本只读核验自动授权激活。
真实恢复时只回前release/两MOD+ADD代码集合；不得删新登记ticket/marker历史或恢复旧DB盖事实。本轮无现场写无需恢复，不改d3或后续ops、不处理M1/source身份。
证据RUNPACK3-PREFLIGHT-20261203.json、runpack3两diff、RUNPACK3-APPLY-REMOTE-20261203.json、evidence-runpack3-apply-9pf760dk。实际模型openai/gpt-6.1-sol，工具均终态。
