# 19:31原邮箱B维护delta：可执行受信启动装配候选

本件只添加维护薄接线与非秘密引用模板，不修改de3f906业务源码或原冻结tar/manifest。
原源码de3f90649cbb2db8e29dfbb76e0c3a8b5f653525/tree3ec37d4537fc23fef765d9a4c32cb87bcd64c6ef；原组合包SHA5d664a5d43e4a4d44c325da58ed12550c719079d3d7375377d6145f760a48f20。
19:31:28首工具process list空、WIP只既有__pycache__；原c30f metadata done无竞争。原交付已有B_MAIL_CONFIGURATION_STARTUP合同及4测，但无同件独立可执行startup assembly；因此仅新增以下薄文件，不复制新业务/身份系统。

## 新增文件
- trusted_startup_assembly.py：19行维护薄接线函数assemble_b_server；原make_b_server原样消费，只有显式mail_configuration=(bindings,transports)传递，无SecretRef解析/登录/发送/身份生成/CLI凭据入口。
- trusted-startup.reference-template.json：全占位受控ref，无任何真实配置值。只说明原TC args/options、PR122保护配置、assets、source_identity、测试transport/收件scope等来源；不是往旧exact schema加键，不是已批准live配置。
- validate_trusted_startup_assembly.py：本轮**一条新增装配检查**，不是旧3+4或小验新增4测。
- STARTUP-ASSEMBLY-TRACE.json：19:36:27.411956开始、19:36:27.805349结束、exit0；真实计数与分层替身声明。
- STARTUP-ASSEMBLY-MANIFEST.json：新文件hash/bytes、原冻结依赖pin与本次消费的实际源码摘要（生成后附本目录）。

## 精确启动调用（候选，现场仍不得执行）
在原受信caller已持有既有TC参数、PR122保护config/source、且按原授权一次构造原(bindings,transports)后：

    from trusted_startup_assembly import assemble_b_server
    server = assemble_b_server(
        *existing_tc_args,
        protected_config=existing_protected_config,
        assets=existing_assets,
        source_identity=existing_trusted_source_adapter,
        bindings=existing_bindings,
        transports=existing_transports,
        **existing_tc_options)

本候选不主动serve_forever、不自己读真实配置/解析SecretRef、不构造真实provider鉴权；原受控启动入口与生命周期保持不变。实际serve/lifecycle仍由原实例合法caller持有。不能直接拿占位模板创建现场绑定。

## 本轮实际命令（已运行一次，勿重复原work-dir）

    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONPATH=/home/xuanjun_dev/.openclaw/workspace-repair-installer/deliveries/email-b-registration-20261203-0528/libs \
    /usr/bin/python3.11 -B validate_trusted_startup_assembly.py \
      --runtime ../validation \
      --work-dir startup-assembly-validation-20261203-1931

实际exec使用上述对应绝对路径、cwd为本岗原workspace；脚本收到绝对runtime/work-dir。未来只有新delta/新授权才换独占work-dir；现有目录含技术DB保留，不删除或重跑。
复用原validation（de3入口hashc6e8ebea…、opsaa1bd4cf…、mail68de1757…），未再复制source或新打运行包。解释器3.11与已缓存比较依赖cryptography46.0.3/cffi2.0.0/pycparser2.23；不pip、不下载/升级。此为新装配技术比较环境，不冒原42.0.8锁验收；原4测42.0.8证据继续复用。

## 新验证到底执行了什么
合成SecretRef resolver→原build_mail_configuration（显式fake opener/SMTP factory/地址resolver）→新薄assemble_b_server→原make_b_server→**原task_center_app.make_server和build_handler**→原PR122 App→真实factory/configured_center/install_mail。
只把TaskCenterHTTPServer socket-owning基础设施替换为无监听NoListenerServer。原make_server不是mock返回；原App由观察包装调用真实实现，真实Center SQL证明配置实际消费。TC模型/MCP工作器均未启动，无账号/会话/消息签发。
source_identity显式转交原reject_untrusted对象以证明不被薄接线替换；没有把它改成“可信”fixture或授新身份。这不是现场可信source已经归位。

## 一次技术结果
- case_count=1，old_tests_rerun=0。
- 配置含fake HTTP/SMTP两个独立binding，实际ready=true、两种transport均消费，原transports对象identity保持，无local sink fallback。
- fake_http_auth_shapes=1、fake_smtp_login_shapes=1；**原authenticate方法在fake IO下走过形状**，不等真实provider鉴权。real_provider_authentication=false，real_network_attempts=0，send_attempts=0，real SecretRef文件读取0。
- 仅构造B/TC处理器，listener_started=false；没有声称live HTTP监听或请求通过。
- 真实技术SQL accounts/sessions/outbox/mail_provider_attempts均0；没有注册/验证码/业务重投或客户数据。
- 原业务文件pin保持，现场/unit/config/ACL/服务及82b拒绝路径均未访问或修改。没有业务源码delta需要原开发接手，本轮无超过60分钟代码卡点。

## 保留待办（技术成功不冒部署）
原实例目标身份、合法测试transport与SecretRef/resolver保护ref、获批收件scope/有效期、可信source_identity/同版实际加载、受控安装启动入口仍由原82b/c30f/维护链按原合同回证。零外发技术装配通过，不代表实际部署或验证码送达；不借拒读路径扩权。
本席原邮箱03负责本维护接线候选；原c30f业务writer/原82b实例保管/installation660接收不变。原3+4/小验4测以及16:07合同报告保持原件/旧结果，原冻结tar与MANIFEST不重写。
