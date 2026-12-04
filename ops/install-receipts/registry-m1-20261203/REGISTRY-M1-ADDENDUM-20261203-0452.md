# 原安维本人：04:50 Registry + 04:53 M1 schema新增输入合并回执

## 首动作与新版本附件可读性
04:52:01实读原移交，不新开M1/TC或新writer。04:55:30收到新增字段后，仅按569ce80/workbuddy/M1文件名在原workspace/deliveries、workspace-developer/deliveries、media/inbound三既有根顶层定位：无对应命名项；**未取得可定位的attachment ID/path/URL，未读取任意别的入站文件**。不能据此断言上游未上传或全机不存在。
M1 v0.2.1 / 569ce80d259f目前仅上游声明，尚不能核受控附件内容/完整版本绑定。具体缺件是一份**该版本脱敏schema＋同版宿主读回步骤的原受控附件入口**（path/URL/attachment ID及完整commit或附件hash），不是再要真实配置或重造schema。
此前长回执写入工具被新增消息打断，本轮test证文件不存在，故本件为唯一实际落盘合并回执；不声称被跳过写入已完成。

## 每字段交付状态（只列名字，真实值/签名URL/token不读取或打印）
| 字段 | 已交/待交 | owner/实际值持有人 | 入口存在性/目标同版读回 | 阻塞 |
|---|---|---|---|---|
| entry.baseUrl | 字段名已交；schema附件/值保护交付待交 | 英国注入owner=本席原安维01；实际值持有人=原M1上游配置保管主体，具名回执待交 | 原保护交付入口未给；v0.2.1读回未执行 | 缺原附件及受控值交付ref，不用旧测试URL填 |
| entry.transport | 同上 | 同上 | 同上 | 不从旧ACP或MCP兼容推定M1 transport |
| endpoint.moduleAdded | 字段名已交；schema/保护值待交 | 同上 | 未取得原端点ref/同版读回 | 不猜路径/方法 |
| endpoint.moduleRemoved | 同上 | 同上 | 同上 | 同上 |
| endpoint.toolCompleted | 同上 | 同上 | 同上 | 同上 |
| endpoint.noticeSent | 同上 | 同上 | 同上 | 同上 |
| M2 session.endpoint | 脱敏字段名已交；实际状态受控ref待交 | 英国配置owner本席；session来源实际持有人待具名证据 | 现有旧provider不等M2；未读真实配置 | 缺同版受控字段状态回执 |
| M2 identitySourceRef | 同上 | 原身份source保管由原TC安维01负责；M2实际来源与其对应关系未交 | 不用TC test provider替代 | 缺M2→原合法source映射ref |
| M2 tenantContextField | 同上 | 原M2 schema/宿主配置登记主体待具名 | 未取得schema/读回步骤 | 不猜tenant字段值 |
| M2 scopeReceiptRef | 同上 | 原TC动作登记/授权岗位；非本席代签 | 当前scope receipt未交 | 缺原已签移交grant/query ref |
| M2 expiresAtField | 同上 | 原身份/授权登记保管主体 | 未取得字段名规范/当前有效布尔 | 不延用旧过期件 |

六M1字段、五M2字段不能因“owner已由本岗承接”而视为实际值在本岗；本岗承接注入/安装职责，不凭空制造上游真实配置。只回受控交付ref/存在性与有效布尔，不索聊天正文。当前同版批准scope/有效期尚未取到对应receipt，Owner核证补件令不替代四动作业务grant。

## 四动作grant逐项（名称已明确，不再泛称未知动作）
| 动作 | 已交 | 待交/原登记责任 | 当前有效性/处理 |
|---|---|---|---|
| moduleAdded | 原字段endpoint.moduleAdded已交 | 原TC登记岗的批准ref、实际scope、绑定主体/tenant、expiry、同版回读 | grant未交，不冒签或调用 |
| moduleRemoved | endpoint.moduleRemoved已交 | 同上 | 同上 |
| toolCompleted | endpoint.toolCompleted已交 | 同上 | 同上 |
| noticeSent | endpoint.noticeSent已交 | 同上 | 同上 |
现已核“英国配置保管=本席01”；**四动作grant登记责任尚没有已签权威移交到本席**，不得以安装owner自封issuer。下面给协调方可接过去的原移交链，而非重述未签草稿定人。

## 双向TEST_ONLY登记/事件口实际结果（无重试04:53原请求）
04:53:34先前urllib两个GET均502，保留REGISTRY-TESTONLY-20261203.json。04:53:56在04:53新增消息到达前已沿原curl相同Host/loopback做一次应用层读回，得到：
- GET /task-center-test/api/public-projection **200**：匿名调度allowlist投影；可见boards/freshness/observed_at/valid_until/snapshot_sha256等。可见字段无Dots方向候选，**不证明Registry无登记**，更不以旧测试记录代正式。
- GET /task-center-test/api/admin/execution-timeline **403 ADMIN_REQUIRED**（未提供身份），已停止；不换身份/借token绕过。新增消息后没有再发同请求。
现装受控代码ref task_center_app.py:330—388/942—966：事件scope=admin检查＋tenant相符＋task/current attempt精确匹配；参数仅task_id/attempt_id/limit1..100/offset0..10000，无from/to时间filter；可查当前attempt现有items.at/source/kind及分页next_offset/unavailable_sources，不回payload或结果全文。代码范围不等本席已获得读授权。

| 方向 | 可核登记ref/task/关联 | 本人接单与结果事件 | 事件时间/scope |
|---|---|---|---|
| 英国→Dots | 父关联原TC号已知；该方向existing TEST_ONLY taskId/correlation_id/登记ref未取得 | receiver本人ack/结果写回与独立readback ref未取得；不以queued/测试提单代替 | 英国事件口存在但本席403；对应task/current attempt及授权未交 |
| Dots→英国 | 同父号；该方向existing taskId/关联/登记ref未取得 | 本人接单/结果事件关联未取得 | Dots受控event query入口/可查字段/时间范围尚无移交；不能借英国口假代 |
不能交“两向各一条真实可验TEST_ONLY登记”，缺的精确件是原方向登记关联＋现行事件query grant/ref，不是泛称整个Registry不存在。

## 原移交反查结果/最后签收/可接走的归档岗
本次实读三类既有移交（不全盘扫）：
1. dot-handoff-20261112/DOT_HANDOFF_INV.md（SHA8267ea57…）+原HANDOFF.txt：收讫11-12 07:13:07，内容为354隔离预览源码，不是双向任务Registry移交，不能因dot字样定保管人。
2. tc-custody-readonly-handoff-20261124/REPORT.md与project-maintenance-custody-20261127/MIGRATION.md §5—6（SHA910f18d7…）：本岗配置/安装职责最后11-27 15:26已签收；**没有Registry owner/四动作grant登记岗签收行**。
3. workspace-platform-engineer/deliveries/original-task-recovery-20261124-1307/REPORT.md（SHA4c0b2d408c771b0e3dba8d9ed7d2edc99c3d7746fdb8b8c68edb91feaa145f6a，mtime11-24 23:19:30，mtime非每条事件时间）：Runner保管交接/PE主会话接回段已证原协调归档入口 **agent:platform-engineer:main**，上游agent:main:main/Owner主线。锚定session88960e37-1c3b-4030-af4f-6c752a117b33/message2568233c-d2d8-4e83-bce1-5fe5cdb72a74本轮history原件读成功，证明是原Runner维护转交，不是Registry ownership。
该原归档最后签收上限：PE主会话已读18:55材料，向Owner协调投递custodian/被动投影请求2691ed75…、TC原task请求7b3e44c7… accepted/queued delivery pending；没有Registry权威保管人实际答复。**queued不算真实接单/移交完成**。
当前有据归档保管岗=platform-engineer原主会话agent:platform-engineer:main（上述REPORT与原repository/controller维护链），英国部署归档=本席repair-installer；两者不自动等于当前双向Registry权威owner。
协调方可将本新增字段与两向查询缺件交回这个已证**原协调归档入口**反查现任Registry登记岗/原签收query grant；本席未另派、未唤醒该会话。应补当前保管岗位及recipient/签收ref，不让最近active/旧作者/系统账号自动充身份。

## 旧测试绑定的可替换任务
当前旧WorkBuddy provider仅存在一条固定测试task常量，配置owner由本席承接；该常量不是TC双向Registry登记，本轮不打印原ID值、不调用。
待交=一条“获准可替换低风险任务”的原ID保护ref＋原批准引用＋未完外效对账结果＋原保管人签收。当前没有这份替换批准/外效收口，状态**未获可替换证据，不实施替换、不重投**。不以Owner03:04补件令泛化成替换旧task许可。

## 本轮可交协调的最小协助
A. 原WorkBuddy M1报告持方补v0.2.1/569ce80d259f脱敏schema+同版宿主读回步骤的受控附件入口（现缺可定位ref，非缺我重写schema）；真实六字段值仅走保护交付给本席注入。
B. 原PE主会话按上面已签协调归档反查Registry当前owner/登记岗，交四动作逐项grant与双向existing登记/本人ack/结果query ref；无现行owner签收就明确最后交接停点，不让本席代签。
C. 原低风险task替换只由原保管链交原ID/批准/未完外效回执，未交不替换。TC/source原链不等待M1/Registry补件，本轮不重新检查source旧清单。
业务/API/配置写、身份变更与服务变更全0；无据的交付ETA不编，当前只读核证已完成。证据两个REGISTRY-TESTONLY JSON；GitHub增量保原ops，远端见GITHUB-REGISTRY-M1-20261203.json。模型openai/gpt-6.1-sol。
