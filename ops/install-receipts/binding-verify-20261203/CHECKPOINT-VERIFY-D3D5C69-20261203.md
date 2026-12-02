# 原安维01本人：d3d5c69唯一新delta回执

2026-12-03 02:41:30+08实际安装；本轮只接原c30f新delta，未唤醒/转派其它岗。已实读CHAIN-GAP及backup-20261203的16项校验，逐项全符；full-line bundle verify成功。原repo HEAD=d3d5c690f7b4466e4061b7da05597a40b6cedeb9、tracked clean，原pycache保留。

## 制品不一致准确披露
当前根目录formal-identity-runtime-4d9eba5.tar.gz实列仍恰旧两runtime，没有host_principal_bindings.py，**未拿它当“三件新版包”部署**。可独立安装的新件已在backup-20261203/runtime/host_principal_bindings.py，受16项清单绑定，SHA与d3提交blob全同。现场另外两件已正确安装，无需重装；故按本轮授权只叠这一个真实delta，不等待重复打包，不修改开发制品。

## 真实安装与验证
base现场1796051422-tc-formal-port-4d9eba5，前像精确等d3父4d9：
- scripts/host_principal_bindings.py：a2beccc0588f70e9a14b987cd0a1056787a293f035fd30bb3395d5bba220ca01 → d576f372a86015cf346b7031095e9473fda1ccfd4c5ce2e2c5e4b241860c9cb3，mode0644保留。
- 原1636文件全核，另1635文件逐件不变；AST证除CLI main外全部顶层定义相同，未变验签/角色/租约规则。
- INSTALL_MANIFEST c4881ad75f3e51295f192e105c44614091ef89098ed1462853a1c6f4a0f37c63 → bc7b15f10e9a38fce6872a22a9383d737d0d4ab6b55346d8085dbdcdea120a94。
原carrier锁下同脚本DRY rc0后--install rc0：sudo -n /usr/bin/python3.11 deliveries/tc-successor-intake-20261128/install-binding-verify.py [--install]。日志binding-verify-dry.log/real.log。原venv真实import并核CLI单主体分发，CLI_VERIFY_IMPORT_OK_NO_SIGNATURE_OR_LOGIN；复用作者新3例+消费17+assembly4，不重跑、不签发合成或真实身份。
current=/opt/xuanjun-task-center-test/releases/1796236890-tc-binding-verify-d3d5c69。独立sha读回三件现均同新版：host d576f372…、source842fe40d…、entry284a6a84…。

## 运行/恢复/正式边界
未reload/restart：仅CLI main修复，当前direct app不调用CLI main，原服务PID4058663/启动21:18:22保持，health/ready200；unit/dropins/两配置逐件hash不变。磁盘CLI已新，正式source实例/entry仍未加载，未切登录身份/worker/模型/权限，未打开DB/动WAL/队列/旧FAILED，未续签/登记或重驱业务。
前像与manifest/checksum在evidence-binding-verify-20261203/before-1796236890，原release1796051422完整保留。代码恢复仅原carrier原子current指回1796051422，不回数据、不删身份历史。
source无新ref输入，本轮未再次扫描19JSON。02:02实证仍是最新已核：原developer binding过期，未取得source config_file及本人合法保管确认。本轮verify修复不能赋予过期件有效性，也不能把owner_grant五字段当登录用途。原EXCHANGE-FOR-3147 permission_metadata明确该已部署grant_signer“仅本task owner_grant用途”；原Owner17:42已批准host attestation本身，不重复索原身份范围。若要用当前更窄受控入口签登录binding，需明确同原task/主体/有限期的受限用途及合法producer，不执行直接私钥CLI绕过。此项责任仍原安维01承接，必要业务代码归c30f，原合法已有凭据保管确认不得由模型生成或借test secret替代。
下一依赖保持：真实source ref/有效同scope binding/保管布尔→无登录source/mapper核证→原获准加载→本人tools/list/targets→首条获准新任务产物及非作者同号验收。后各环NOT_RUN；未冒首条验收通过，未产生新HTTP首拒绝。

## 远端备份合并
远端实际tip e5163bc与作者d3分叉，正常双亲merge **cd0f4b0cfd498a50e8dc07558569a5c9d1754a45**（parents e5163bc,d3d5c69），tree9b3cf6f8e25993a5213064f5f304dd8fb370878f。断言scripts/tests与作者d3相同、ops与远端旧tip全同；无工作树/分支/index改动、无强推。02:41:59 GitHub API完整读回merge commit。制品/安装回执后续tip见GITHUB-BINDING-VERIFY-BACKUP.json，所有前序ops保留。
实际模型openai/gpt-6.1-sol；工具均终态。两防回归/开发9.3沿原会话实读，未代业务开发。
