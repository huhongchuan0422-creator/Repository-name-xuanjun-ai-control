# 原TC QA/SECURITY/ACCEPTOR OAuth身份准入最小修复（未安装）

原task tc-real-development-20261123-4d99c26f2b07 / c30f原writer。候选branch candidate/tc-producer-ledger-merge-20261117，base bfd603f7b67a1d0dcb1eaf0f5a954df3c15d5d94，首工具tracked clean。原bd1证据UPSTREAM-RESULT.md已实读：三原账号登录200但authorize403 MCP_OWNER_REQUIRED；无密码/state/token正文。本席未接触上海目录、生产DB、现场凭据/配置或原10/10业务执行。

## 故障链与最小差异
配置不能独自修：旧app入口在读取mcp_auth_store.authorize之前无条件排除TASK_REVIEWER/TASK_ACCEPTOR；旧store仅EXECUTOR调用trusted authorization_identity，旧DevelopmentHost.oauth_identity也只筛EXECUTOR。这三个代码断点不能通过正常增加三岗binding消除，不应通过给三岗ADMIN/EXECUTOR绕过。
只改三件：
1 task_center_app.py允许TASK_REVIEWER/TASK_ACCEPTOR走原authorize函数（仍需有效原session；其他角色保持MCP_OWNER_REQUIRED）。
2 task_center_mcp_auth.py三种非admin开发角色统一调用原trusted resolver及原identity tenant/principal/project校验；无resolver/binding拒绝，不给project-mcp兜底。仅ADMIN保留原默认project逻辑；普通角色直接调用store也不获得默认project。
3 task_center_mcp_development.py原oauth_identity按session角色映射原binding phase：EXECUTOR/REVIEWER/ACCEPTOR，同tenant+principal过滤、唯一project、按原binding actions算read/submit。QA/SECURITY仍是两个原principal/role_id/review_kind的各自binding，不在请求里选角色/审核类型/root。未添加角色授权、复制binding、默认candidate_root、第二OAuth/凭据体系。

OAuth不接收调用方task/root/review_kind声明为权威；它只把caller绑定到原project。每次开发RPC仍用原task_id查该tenant/principal/project的原binding，再核current attempt/spec/checkpoint/contract、实际assignment phase/review_kind/role_version和authority_identity；review的candidate_root仍取原binding并走原受控文件检查。该rpc方法AST与base完全相同，未动角色职责分离/签名/候选/写者检查。OAuth成功不代表review/finalize可用，更不是赋全scope。

## 实证
base-reproduction.json：使用旧app源码+同一有合法三岗binding的合成fixture，三例登录200且authorize403 MCP_OWNER_REQUIRED，证明入口代码缺陷不依赖现场配置缺失。
最终新增6项定向测试exit0：真实原HTTP parser/handler/login/FileTestIdentityProvider/SessionStore/DCR/authorize/token/exchange/authenticate/DevelopmentHost，均临时SQLite+内存HTTP，无监听。三岗authorize302、token200、bearer保持本人tenant/principal/project，visible只有原review/status或finalize/status，executor apply拒绝。缺binding/错phase/错tenant/普通role/多project/缺resolver/越scope/错redirect/PKCE拒绝；executor/admin原链通过。伪造principal/project/root/review_kind参数不能改原binding。原下游task/root/review_kind/职责分离守卫做AST保留断言，不执行业务。
首轮5项因fixture忘传model_master_key在DCR即404，非产品新故障，保first-fixture.log；补fixture启用参数后最终6项通过。系统Python3.11+原已有vendor46.0.3比较依赖，未装依赖，不冒42.0.8锁或正式OAuth验收。
命令：在候选repo运行python3 -B tests/test_review_role_oauth_delta.py。原正式10/10及旧业务/lease/查询/邮件测试未重跑，模型/业务执行/真实监听均0。本地合成token/cookie/code仅内存，不存日志/GitHub；日志只含安全路由/错误码和断言结果。

## 原82b安装 -> 原bd1三连接复测
本候选Git base不是现场整树证明。INSTALL-MANIFEST三件before/after仅本源码前像；原82b先核当前release路径/已装版本/同范围在途writer，并只读比对这三件。匹配before才能沿原维护入口使用runtime-only.patch；已有after不重复应用，未知hash则只导出此三件非秘密代码片段/hash对账，不读密码/配置密文，不整文件替换未知WIP。保存实际before、原启动方式和回退点；不改User/权限/unit/角色/租约/worker开关，不部署业务执行版。
若现场DevelopmentHost未配置原三岗binding，先由原维护补已有批准scope映射（不由源码writer造tenant/task/root/review_kind/authority），分别回mapped布尔及非秘密pin。该配置缺项与已证入口代码缺陷分列，不以代码已修冒配置齐备。源码三件未知前像不强上，不反复索密码。
加载磁盘三件SHA -> 原维护重载后实际加载版本 -> 原bd1沿原官方CLI三连接授权/本人身份及原task status读回三段分列。PKCE redirect/client校验保留，bd1原保护域完成登录/码交换，本席不代签，不把合成通过冒独立验收，不review/finalize真实业务。
回退仅三件实际前像并沿原维护路径重新加载；保所有DB/OAuth表/历史token/session/审核记录/未知外效，不删或重投。若维护按原授权需要撤销本次实际产生凭据，在原OAuth维护入口单独登记，不假设代码回退能撤销token。

未完：现场三件前像/实际加载、原binding配置齐备布尔、原82b安装号、bd1三原连接复测与三岗本人审核。writer不自批。GitHub普通push失败则保具体错误及未同步result，本地commit/bundle不冒远端成功。
