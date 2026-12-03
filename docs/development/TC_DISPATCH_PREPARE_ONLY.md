# 原d304调度：准备与启动分离（原工单tc-real-development-20261123-4d99c26f2b07）

## 最小分离，不造第二生成器
- test_model_orchestration.ModelOrchestrationTests：抽出原_prepare_state；原setUp仍创建原provider HTTP server。prepare_only只建原合成ledger/注册数据，不建server/thread、不调用原TestOnlyExecutor.start。
- test_registered_dispatch.RegisteredDispatchTests：抽出原_prepare_dispatch，原setUp及prepare_only复用同一provider/model/role/qualification/connection/host_config/role_contract构造。原已修2b/d304完整合同必须随包，不能调用更早缺合同的已装测试生成器。
- test_identity_entry_dispatch_startup.IdentityEntryDispatchStartup：抽出原_prepare_inputs，原setUp仍保持旧路径；新模块级prepare_only(output_root, entry_script=...)组合上述原准备方法，生成原source/anchor/development/dispatch/handoff完整fixture输入，不调用setUp或entry.main。
- tools/tc_dispatch_prepare.py仅薄CLI转调该API，不重复生成字段、不改原受信启动/鉴权/租约系统。

准备时明确不做：监听/worker/真实provider或模型调用/真实签发/业务网络/entry.main/任务start。原in-process QualifiedAdapter只生成原合成资格事实；source里的Ed25519签名/数据密钥/登录值均原测试fixture，仅本次合成task，不是正式身份或权限。

## 原82b加载调用（方案，开发未改live）
本席首核03:58:43，源码HEADd304，tracked clean仅原pycache，原调度writer续接；0356维护目录在本工作域不可读，不影响导出函数，不索生产ref。维护岗可在已批准独立目录的NEW child使用：

    from test_identity_entry_dispatch_startup import prepare_only
    manifest = prepare_only(new_private_child,
        entry_script='/opt/xuanjun-task-center-test/releases/1796312768-tc-startup-d30407b/scripts/task_center_development_identity_entry.py')

或同一薄CLI：

    PYTHONDONTWRITEBYTECODE=1 <原解释器> -B <准备staging>/tools/tc_dispatch_prepare.py \
      --output-root <0356独立目录下尚不存在的新子目录> \
      --entry-script /opt/xuanjun-task-center-test/releases/1796312768-tc-startup-d30407b/scripts/task_center_development_identity_entry.py

准备staging维持tests/tools原相对结构，加载本件三个原测试生成模块及薄CLI。RegisteredDispatchTests原importlib按staging根/scripts解析原model模块，故可用只读文件映射/符号链接使staging/scripts指向固定d304 release/scripts（不要指current，也不复制本地旧脚本覆盖现场新成果）；或在原已有同版独立release副本覆盖本件tests/tools后调用。stage只涉及开发/独立副本，不能往live测试目录叠写或更换运行身份。依赖仍用该原已获准解释器/缓存，不安装/切私有venv。

output_root必须是尚不存在的新目录，由API创建0700；保护已建0356目录及其manifest/argv/host-map，不覆盖原文件。输出：
- data/state.sqlite3及原fixture锁目录；task保持READY，未start。
- input/原source、anchor、合成私钥、开发/dispatch/handoff配置及两原测试上下文key文件。全是合成数据，不能拿去正式登录或签发。
- artifacts/、ledger/：原handoff合同引用的独立目录。
- PREPARATION-MANIFEST.json、startup-argv.json、host-map.json：0600，绑定全部生成件SHA/大小/模式、准备过程中真实加载的源码依赖及固定release加载文件hash、解释器/比较依赖版本。目录700，数据文件600。
startup-argv.json只渲染后续命令：固定entry路径、db指新data、host127.0.0.1、port0、无worker/outbound flag。准备绝不执行它。

## 消费检查与阶段边界
新增test_dispatch_prepare_only一例，不跑旧6测：socket/thread/原setUp/entry.main/app.make_server/ModelScheduler/原task start都挂拒绝哨兵。产物经原HostProvenanceSource/DevelopmentExecutorMapper、load_host(db_path)、handoff load_config、dispatch config/check_existing_bindings、RoleContractResolver读回，源签名/字段/原绑定可解析，无会话/assignment/model_request。
任务保持READY且尚无attempt-b启动准入；原resolve_planned此时拒TASK_CONTRACT_UNKNOWN是保留的原执行边界，不是缺host_config/role_contract，不为让准备PASS偷start。实际启动、该合成task的原start/lease及后续assignment/执行单独归已批准原入口/维护验证阶段。准备完整输入并不替代那一步，也不需要生产保管字段。

本轮比较环境为系统Python3.11+原仓已有cryptography46.0.3；未安装，不能冒原42.0.8锁环境验收。测试默认PYTHONPATH=scripts:tests并使用现有依赖路径；实际阶段请保原82b已核依赖。生产code/scripts零改，原旧test_*断言保持，旧6测未重跑。

## 交付与回退
本件只改tests中3原生成模块，新增prepare-only测试、薄CLI和本文档。安装应用于独立准备副本；核文件before/after SHA，原d304 runtime/签发/host/dispatcher代码不动。包不含任何生成私钥/source JSON/真实配置或DB；合成输出仅留本次独立目录，不进GitHub。
回退准备接线仅还原3测试模块至d304并撤新CLI/新测试/文档，不撤d304 runtime、不改live/unit/Gateway/邮箱branch；保已生成目录/原manifest/回执/WIP。若已有后续未知外效，不能删DB/WAL或重投；本轮从未启动服务/任务，无需现场回滚。
