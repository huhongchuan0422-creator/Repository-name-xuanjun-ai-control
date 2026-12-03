# 原identity entry → 受信host → dispatcher加载修复（20:18断点）

原任务tc-real-development-20261123-4d99c26f2b07，base2b0a82ca7580506ab47fbce89e6b557fd78eed81。仅增量，不重打/覆盖原2b源码冻结包；邮箱de3与719均不动。

## 实执行首失败与修复
1. 原task_center_development_identity_entry.main两个parse_known_args使用argparse默认缩写。启动参数含--host-provenance-config-file和合法--host 127.0.0.1时，外层将后者匹配前者，selected的source路径被改成127.0.0.1，HostProvenanceSource打开错误文件，FileNotFoundError；不是现场权限或缺binding。
2. 精确解析后原开发路径成功登录，但带现有--handoff-runtime-config-file时只进development_main，最终app.parse_args拒绝该参数SystemExit2，完整RoleContractResolver/HandoffHost没有消费者。
修复仅关闭这两个外层parser缩写；显式带原handoff配置则把同一合法source/mapper对象传原handoff_launch.main，继续原runtime.main/app.main。无该参数仍走原development_main；不新增source、auth、host配置schema或服务身份。原下游所有验证原样保留。

## 加载合同（只准备，维护岗执行不在本轮）
原命令/已有保护引用不变，--host仍是原监听选择器，不再被误读为source路径：

    python3 -B scripts/task_center_development_identity_entry.py \
      --anchor-public-key-file "$EXISTING_OWNER_PUBLIC_KEY_FILE" \
      --host-provenance-config-file "$EXISTING_HOST_PROVENANCE_CONFIG_FILE" \
      --mcp-development-config-file "$EXISTING_DEVELOPMENT_CONFIG_FILE" \
      --handoff-runtime-config-file "$EXISTING_HANDOFF_RUNTIME_CONFIG_FILE" \
      --mcp-dispatch-config-file "$EXISTING_DISPATCH_CONFIG_FILE" \
      --db "$EXISTING_CANONICAL_DB" --tenant "$EXISTING_TENANT" \
      --host 127.0.0.1 --port "$EXISTING_PORT" \
      --external-origin "$EXISTING_APPROVED_ORIGIN" --enable-mcp \
      --test-authority-key-file "$EXISTING_TENANT_CONTEXT_KEY_FILE" \
      --model-master-key-file "$EXISTING_MODEL_MASTER_KEY_FILE"

此处全部EXISTING引用由原保管岗提供，不写秘密、不替造配置。context key是原CLI名字，不代表切换执行身份。完整host配置必须enabled且同tenant，原lifecycle/artifacts与ledger根必须已有，contracts/intake_plans须来自原受信合同。原dispatch config精确匹配tenant/principal/project及role/provider/model/connection；development binding仍要求原唯一EXECUTOR映射TASK_EXECUTOR，不授admin。默认不启MCP worker/Codex/外发。本增量没有支持在HTTP/RPC传source或host对象。

不传--handoff-runtime-config-file仍为原开发轻入口，不自动创建完整dispatcher host。显式提供该selector仅为消费已有合同，不把JSON当任意代码插件，不绕过enabled/tenant/验签/权限/租约。

## 实际隔离验证边界
新test_identity_entry_dispatch_startup五例+原entry调用接缝一例：原entry.main直接构造真实source/mapper→原完整launch.main→runtime FormalSessionStore/HandoffHost/RoleContractResolver→app.main→真实loopback HTTP登录/OAuth PKCE/MCP assignment。只patch serve_forever收敛到有限handle_request与make_server透传spy，没有替换source/consumer/dispatcher/验签结果。原registered fixture仅复用temp ledger/合成角色provider，未重跑其旧18例。源签名是测试temp内新合成密钥，不是正式binding。
HTTP实证：login200角色TASK_EXECUTOR；DCR201；authorize302；token200；assign200；重复assign200且duplicate；dispatch400 MCP_DISPATCH_WORKER_DISABLED，0 model_requests，0 worker。最后这个拒绝是保留的执行边界，不是代码未装配。五例还覆盖unsigned source拒绝、wrong tenant监听前拒绝、disabled host拒绝、无host selector原开发路径401/200。
环境：系统/usr/bin/python3 3.11.2未切私有venv、未安装。系统初始缺cryptography，日志base.log保留；诊断使用原仓producer-test-assets/deps现有46.0.3，版本在TRACE。它不是requirements-authority.lock的42.0.8同版验收，原维护/验收岗需在其已有获准锁环境复测本增量。不得为此更新锁或用46结果冒42 PASS。
没有真实Agent/provider调用/业务身份，未部署/签正式binding/读取真实秘密或生产DB，未运行controller/受拒state/proc对象。

## 回退
代码最小回退仅把scripts/task_center_development_identity_entry.py恢复base2b同文件；新测试/本文档可保留证据或从候选移除。原2b包与719不变，DB/WAL、保护配置、安装回执/未知外效不删。维护岗若仅撤完整host加载选择，可省略原handoff-runtime selector，回原开发路径；这不是撤销已发生assignment/业务的恢复方法。
现场由原82b核before/after文件hash、启动选择器、实际加载版本与原受保护输入。缺正式source/binding/host合同仍显式缺件，不拿本测试签名或路径补上。
