# 小验原会话执行路由故障：只读诊断
开始2026-12-03 07:03:52+08现场date/配置结构投影；在此之前首工具已实读原product-acceptance-ai:main d338历史完整argv/result，工具成功，无shell exit。现场只读命令均exit0。未执行接收端hash、未代独验、未重包/重投/复制developer目录，不改config/ACL/mount/策略/身份，不重启Gateway。

## 故障层/实际上下文证据
原会话agent:product-acceptance-ai:main，run d338d705-8967-49a8-8410-b1199eceeb4d：
- read相对MANIFEST成功：tool call call_0b56def72fdd4d069553a1384dfb2d38，nested read timestamp1796252480115，message eff92739-bf93-4a3d-83fd-634209e0da52。文件已标来源97352、recipient本会话；这证明read入口可见，不代完整SHA/包成员已验。
- exec原请求tool call call_24b16b4c08b44c6fbf7bc287f6cdd858，host参数省略、workdir=/workspace，python3哈希命令。07:01:38+08返回exit1/FileNotFoundError；trace显示/usr/lib64/python3.6/pathlib.py，result cwd=/home/xuanjun_dev/.openclaw/workspace-developer（message21970de5-b2f4-428c-9af2-f23f3dd942f6）。不是小验授权工作区且Python版本不同。
- 已证故障为read/exec的执行placement/cwd映射分裂，发生在首次open包之前；不是解包/依赖/测试失败，也不能据FileNotFound判本人工作区未收到包。包与manifest的接收端SHA仍PENDING。
- 原package336bc80400a9cd4391508992e1d568d92ccd44baf78b5fa1caf681c93d222850、manifestad00dd94e2a98b1dbbf80d6ff0e760722b9f4008fe258af35b8a063b7b0ecafb不变；投放端到原workspace-product-acceptance-ai已签ref保留，不复制错误目录凑过。

## 配置只读投影（不输出其它字段/秘密）
原/home/xuanjun_dev/.openclaw/openclaw.json结构agents.entries键，不是agents.list。本轮已按真实结构定位：
- agents.entries.product-acceptance-ai.workspace=/home/xuanjun_dev/.openclaw/workspace-product-acceptance-ai。
- agents.entries.product-acceptance-ai.sandbox：mode=all、scope=agent、workspaceAccess=rw。
- agents.entries.product-acceptance-ai.tools.exec.host=gateway（显式）。
这可解释exec可选宿主而read依agent sandbox的分流，是明确配置层线索。**不是已取得有效session覆盖/运行路由trace的等价证明**，也尚不能断言该字段单独导致请求workdir被忽略并回落developer。配置声明和d338实际结果分开保留，不把磁盘配置当已加载状态。
07:03前main已有官方session_status：Execution=docker/all、Auth oauth，父官方读回而本席没有status工具；不能拿Execution标签断言每个exec必在container。

## 支持机制与查询缺口
已实读安装版官方docs/tools/exec.md：host省略/auto继承agent及session placement；exec.host=auto在活动sandbox时应选sandbox，gateway显式配置可固定宿主；官方支持授权发送者在**原目标会话**通过独立/exec查看当前解析默认或/exec host=sandbox设置会话placement；内部UI持久覆盖需operator.admin。此为官方入口说明，不在本席通过shell执行slash或RPC。
本席catalog两次定向搜索没有session_status/原会话effective sandbox/exec-route的受支持只读工具；未绕CLI/RPC/直接容器检查。精确查询缺口：目标session的effective exec host（agent+session覆盖来源）、实际sandbox绑定/默认cwd映射、为何/workspace请求回落developer的执行路由决策记录。main若有官方session_status/会话执行设置只读面可补该投影；不得让小验继续改宿主路径试错。
只在原目标会话由授权Owner/operator查看/exec当前解析设置，然后经Control UI官方agent/session设置核对原workspace/sandbox/exec路由，是现有支持恢复入口。先看effective结果，不为诊断改设定。

## 路由保管责任/如需变更的精确范围（待Owner，不执行）
本席岗位只证TC安装配置保管，不自动持Gateway执行策略写权。原product会话工具路由具名保管岗/签收ref本轮定向会话搜索未取得，UNKNOWN；不能从PE归档链猜其为Gateway writer。实际配置保管主体应为Gateway Owner/operator官方设置入口；main协调核现有保管签收，不能把本席或小验自封该岗。
优先候选是授权operator在原product-acceptance-ai:main会话层纠正placement到其已授权sandbox，**不是放宽安全策略**；需先核effective session能力和官方支持，不由本席先改再报。
若确需配置修正，最窄候选字段仅agents.entries.product-acceptance-ai.tools.exec.host由显式gateway调整为官方auto/sandbox语义（具体值由原设置/schema读回确认），其它workspace/sandbox/access/allow-deny/凭据/其它agent全部保留。影响该agent现有及后续exec placement，可能停止其宿主执行能力；这仍是配置/执行策略变更，须Owner决定并由原官方配置保管岗处理，不shell改openclaw.json、不重启Gateway。单会话覆盖影响更小，应优先评估；不能承诺修一个字段就能解决所有cwd问题。
恢复验证必须由小验本人原会话先做无文件的受控context probe（effective host/cwd/interpreter版本），对上本人授权workspace后，才本人核原包与manifest两SHA/安全成员并签收，再原719记录继续独验。不得由本席代验或把工具exit0/投放端hash作接收端证据。

原97352维护、719独验、d338接件失败全部保全；本轮诊断不新业务派单。所有本席工具终态，包未动。模型openai/gpt-6.1-sol。
