# 给aa281 / 原c30f：caller启动接点（不改现场）

已核已装a520固定scripts公开源码；未读受拒80-mcp-observer-r2.conf，未查保护provider/凭据，未改unit/服务或发信。aa281 maintenance-preparation-1220模板/单HTTP候选为上游报告，不冒已收制品或可部署。

## 可复用映射结论
本席已持原unit安全投影与交接材料**没有已核可消费的Unix socket路径、pinned nginx UID、source_identity启动映射ref**。这仅是本投影覆盖不足，不能称整机无该映射。基础unit:10是direct scripts/task_center_app.py；最终有效argv缺customer-runtime按aa28112:14现场报告归因，本席因drop-in读拒未独核完整最终argv。基础unit不等最终解释器，不用它退回系统python。

## 精确已装代码接点
- scripts/task_center_app.py:1820—1821 main(..., customer_source_identity=None)已有keyword注入口；:1969—1972将其传给load_b_server_factory；:2031—2032 direct __main__调用main()，没有注入参数。
- scripts/task_center_pr122_mail_startup.py:19—21加载runtime并把None转换reject_untrusted；:24—25原provider组装与source_identity分开，runtime值不能自动建立可信caller。
- scripts/pr122_customer_source.py:11—21 TrustedNginxSource(uid)是既有消费类：:13要求positive int uid，:16实际connection.family必须AF_UNIX，:17—18 SO_PEERCRED uid匹配，:19—20只接受一个被可信代理覆盖的X-Xuanjun-Client-IP。:31缺映射时拒绝TRUSTED_PROXY_NOT_CONFIGURED。
- scripts/task_center_pr122_mail_boundary.py:53—68保留source_identity输入，不能省略/改成从任意HTTP header信任来源。

## main向原c30f续代码的最小范围（不新增第三配置文件门禁）
1. 复用main现有customer_source_identity keyword及既有TrustedNginxSource，不造Owner=EXECUTOR/caller、不用fixture放行。原启动bootstrap在main调用前消费**原已批准的**peer/socket与pinned UID绑定并注入；如何承载该已批准映射由原候选既有runtime/启动接口承接，不要求Owner新造身份或第三文件/action登记。
2. 仅注入对象仍不足：现有TrustedNginxSource明确拒AF_INET，单HTTP/TCP入口若不走真实AF_UNIX连接将真实拒绝。因此原c30f还须在同启动assembly接通与既有代理合同一致的实际Unix listener/accepted connection；若现有候选已实现，交同版代码位置/测试即可复用，不另造第二监听或改Gateway。不能拿HTTP forwarded header伪造Unix peer，也不能为单HTTP候选直接删除peer校验。
3. socket路径、UID具体值在本席投影中UNKNOWN，不能猜nginx默认UID/把TC服务UID当代理UID。按原现行接线映射消费；若该原映射确未登记，由原代码接件明确其接口缺项，不能由安装岗造政策值。只交非秘密ref/匹配布尔，不向聊天输出客户origin/身份正文。
4. 最小验证是离线fake transport与synthetic Unix socket验证：同pinned UID成功路径、TCP/非匹配UID拒绝、direct启动未注入仍reject；原mail builder的真实认证/发信不用于测试。保留d1a+a520全部当前成果；当前仅交代码接点，不安装候选、不改unit/restart。

runtime/provider保护ref仍归aa281准备，不由本席复制或增加第三文件。MCP OAuth与此caller接线独立。原c30f由main沿既有任务登记续办，本席不新派人/新建任务。
