# 原TC TASK_CONTRACT_UNKNOWN 定点修复交付

任务 tc-real-development-20261123-4d99c26f2b07；原小开01/原run026f7833续接，未新建业务任务或writer。实际模型 openai/gpt-6.1-sol。
开始06:18:40+08（工具UTC 2026-12-02T22:18:40Z）：首命令 date/git branch/rev-parse/status exit0，HEAD=d3d5c690，tracked clean仅旧pycache。随后确认cd0f4b0/31c8bbc是正常ops后继，scripts/tests与d3同字节，原分支仅FF至31c8bbc，保全部ops历史；未覆盖WIP。两防回归MD、开发9.3、PREFAIL9.13已按指定路径重读。

## 身份/版本
权威repo deliveries/tc-portable-source-20261127/repo，branch candidate/tc-producer-ledger-merge-20261117。
base=31c8bbc58d3a6446fafa37100c1d361a9dc07a67（包含cd0f4b0及d3）；result=2b0a82ca7580506ab47fbce89e6b557fd78eed81；tree=991203507add91b004da12b626ddc238f66201ba。
只改两件测试文件：原test_registered_dispatch.py + 新test_registered_dispatch_same_task.py。所有scripts、requirements-authority.lock相对base零差异。无需安装业务runtime、无需重启、无需补新生产配置。

## 复现与原因：区分症状和已证原因
安维原D3-RETEST/IMPORT-RESULT跨挂载不可读，按父提供的准确trace续接，不扫描外区。已实读当前task_center_mcp.py dispatch/_registered_dispatch、RoleContractResolver、test_mcp_dispatch_host.start_host（原86–100段）以及handoff_launch.main（当前118）装配。
base-three.log真实复现派单test原45行→mcp364 TASK_CONTRACT_UNKNOWN。已证直接原因是旧测试只传control/project/roles，缺host_config、host_identity，且未装配现行role_contract；绑定connection_id=None，不具注册派单所需ACTIVE MODEL_INFERENCE连接。不是缺runner、不是crypto、也不是生产授权失效。
复用已有合法隔离fixture：由原ModelOrchestrationTests造临时TEST_ONLY ledger/role/provider，以其capabilities_json和task.spec_sha256构造RoleContractResolver(contracts,intake_plans=[])；用原ConnectionManager登记loopback-only合成凭据连接；传同tenant/project/subject的host_config/host_identity。worker沿原MCPWorkerAdmission同DB校验。已有登记task走_registered_dispatch，不调用task_submit，所以intake_plans为空且新任务intake计划=N/A，未硬造授权/新合同系统。

逐字段状态（同版HTTP trace中contract_field_matches全部true）：tenant/project/task/attempt/spec SHA/role/role_version/role_scope/provider/principal=已匹配。来源分别为同临时库gateway_task_metadata/tasks/role_templates、现有host config、真实OAuth交换后的隔离token身份。未测=正式source/真人Agent/正式部署身份。原bare facade仍单独测试为TASK_CONTRACT_UNKNOWN且零model_requests，guard未删。
补装配后原18例全部通过。三处旧负例的期待错误更新为当前resolver更早拒绝的TASK_CONTRACT_UNKNOWN（无assignment或project漂移），零assignment/零queue断言完整保留，未放宽为任意ValueError。

## 当前测试证据（不冒原未挂载argv）
- dispatch-positive.log：原失败派单case 1/1通过。
- registered-final.log：该文件18/18通过（含原17case+新增bare facade拒绝）。
- recovery-idempotent.log、attempt-association.log：选定既有结果恢复prepare幂等/交接attempt隔离各1/1通过。安维原3例的另外两例已过事实按桥交复用；原D3-RETEST完整argv未挂载，不能假称本地所选两例就是原命令。
- 首次base-three组合试验另发现旧test_execution_intent_delta跨目录强插旧candidate，导致本地恢复case导入旧MCPTaskService无write_admission（base-three.log保留）；未修改这条无关旧fixture、未冒现场同宿主失败。正式交付命令用分进程选定现有suite，不拼接跨目录环境。

## 同一任务最小贯通，不拼独立恢复case
same-task-http.log：真实loopback HTTP /mcp→dispatch_rpc→原注册assignment/queue→原后台ModelScheduler+MCPWorkerAdmission→provider首动作接收原任务引用→result_json持久化→HTTP status SUCCEEDED→同一task/attempt/request对应结果sha作为candidate artifact→原CandidateLifecycleMCP TEST_ONLY入口→注入terminal后checkpoint前中断→同candidate恢复与重复回执→独立SQLite连接读回。
trace单列：HTTP_ROLE_ASSIGNED / HTTP_QUEUE_ADMITTED / ISOLATED_PROVIDER_RECEIVED_ORIGINAL_REFERENCE / HTTP_RESULT_READBACK_SUCCEEDED / SAME_TASK_TERMINAL_CHECKPOINT_INTERRUPTION / SAME_CANDIDATE_CONTROLLED_RECOVERY_NO_REEXECUTION / INDEPENDENT_SQLITE_READBACK。
同一demo-b/attempt-b/request/candidate全程关联，model调用1、attempt1、terminal1、release1；最终request=SUCCEEDED，candidate=ACCEPTED，task=SUCCESS/REVOKED，结果SHA一致。QUEUED仅入队，非执行完成。
新增贯通最初两次不匹配也保留：project mismatch（原测试demo-project与当前TEST_ONLY controller OAuth固定project-mcp）已在临时图/host policy初始化对齐；provider assignment ambiguity（提前在同provider下配了review角色，resolver要求当前provider唯一assignment）改为执行后、审阅前登记原review角色。业务guard全未改。

### 严格边界
HTTP服务器、SQLite、OAuth PKCE/token校验、队列、worker admission、scheduler、事务/终态/资源释放、候选恢复入口均真代码。Provider=明确本地替身，首动作仅将原号引用写入合成协助结果，不是真Agent改码；身份、controller、reviewer/acceptor均原TEST_ONLY fixture，不能视为正式授权/真实非作者验收。候选恢复走现有TEST_ONLY lifecycle API，未宣称正式HTTP acceptance/handoff-backup证据已过。原业务号只作输入引用，未查询/提交/重放生产旧FAILED，生产DB/lease未动。
本容器command -v codex/openclaw exit127仅证明本沙箱PATH无该CLI，不说明主控05:51已通入口不可用。已知ChatGPT codex OAuth不得替换为付费API，本轮所有provider连接loopback替身，无外部API调用。下一真实Agent回合应沿原安维已通controller入口注入原合法适配器，不能把本trace当成那一步已验。

## 环境事实
安维桥交06:07:23同宿主3.11.13/cp311 x86_64，隔离cryptography42.0.8+cffi2.0.0/pycparser2.23 import/Fernet exit0：已复用，不重装、不以旧shell126/EACCES判当前阻断。
本席工具容器实测Python3.11.2、cryptography42.0.8、cffi2.1.1（local-environment.txt）；未重装依赖。本地结果不冒安维06:07精确环境复测。原82b应在其已修隔离site按原D3三例命令叠本两件重测，再跑same-task test。原206hash基线保留，本次仅替换test_registered_dispatch并新增same_task test，核sidecar哈希。

## 交付/安装回退/剩余点
本目录tests-only tar恰两件，无凭据；patch+bundle以31c8bbc为base、bundle verify OK。source-files.sha256含两测试与未变guard/lock版本。原82b仅更新隔离测试副本，不动current/service/unit/ACL/源DB/旧FAILED。回退=还原隔离副本中test_registered_dispatch基线文件、停止使用新增same_task测试；保本轮日志，不回滚业务代码/数据。
唯一下一技术验收点：原82b在已修同宿主隔离site复验此包，并通过原已通controller/ChatGPT codex OAuth合法Agent边界完成真实首动作与回执；当前替身边界已明确，不泛称缺runner。正式source登记仍为独立事项（ed43 config ref/binding与保管回执），不阻本次合同装配修复，不冒整链独立验收完成。
GitHub：原分支两次真实ls-remote均exit128 Could not resolve host github.com，remote-readback*.log留证；未强推/换身份/改origin。本地result未证远端收到，需原维护宿主通道核远端tip后普通FF增量备份（保31c8bbc与cd0f4b0）。
