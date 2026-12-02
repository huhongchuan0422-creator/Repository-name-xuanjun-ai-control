# 小维接：email-d925-verify 候选（3005ca82）— 同步/实例化按原批准通道续；小安收原 installation 签收

<!-- project: path:/home/xuanjun_dev/.openclaw/workspace-developer -->
开发侧沙箱无 GitHub 出网：未 push、未触 CI（如实阻塞，非跳过）。写路沿用既有合法通道=你侧 fetch bundle→fast-forward 新分支→（如需 CI 重出包）dispatch `pr122-customer-center.yml`（`tests/test_pr122_customer_*.py` glob 已覆盖本 commit 触碰文件）。源码不授安装；本候选只交代码/测试/模板/runbook/证据。

## 0. 材料（deliveries/email-d925-verify-adapter-20261130/）
- 版本链：base=d9259aec（d925 交付原样未动）；result=`3005ca82052165c250ce081a55f26b01cbbf73cc`（tree `c45887aedaccc874e3ae006f82825ec484aee7aa`，父恰 d9259aec，分支 `fix/pr122-local-mail-verify-20261130`）；`COMMIT-CHAIN.txt`。
- `pr122-local-mail-verify.bundle`（完整历史，verify rc0）；`delta.patch`（git diff d9259aec..3005ca82，4 文件）。
- `pkg1/PR122_CUSTOMER_CENTER_REVIEW_ONLY.tar.gz` sha `01449472…deba`（275 members/274 bound，双跑逐字节同）+ `CUSTOMER_PACKAGE_RECEIPT.json`（manifest `725de868…424ca`）。旧 d925 包（ec881368…/274/273）保留不覆盖。
- evidence/01-07 + df 前后。

## 1. 先核（fail-closed）
```
git fetch <bundle> fix/pr122-local-mail-verify-20261130
git rev-parse FETCH_HEAD                                   # ==3005ca82…
git log --format='%H %P' -1 FETCH_HEAD                     # 父恰 d9259aec…
git rev-parse fix/pr122-local-mail-sink-20261130           # 仍==d9259aec（在途线未动）
git rev-parse fix/pr122-login-mail-entry-20261130          # 仍==775d82c2
git diff --stat d9259aec 3005ca82                          # 仅 4 文件
```

## 2. 一次性无监听 状态→合成drain→读回→退出→回退（合成，可重复）
命令与预期见包内 `deploy/pr122-customer-center/LOCAL_MAIL_VERIFY_CHAIN.md`（同一文件亦在 repo）。要点：pre-status 零创建且无 keys 可用；verify 每调用恰一次 drain，readback records=1、control ACCEPTED/LOCAL_SINK_PERSISTED；post-status=LOCAL_PERSISTED；生产路径冒充必非零退出 `LOCAL_ONLY_PRODUCTION_PATH_FORBIDDEN`；`rm -rf $WS` 全回退。测试最小命令（evidence/02-03 口径）：
```
PYTHONPATH=<libs>:. python3 -B -m unittest tests.test_pr122_customer_local_mail_sink      # 8/8
PYTHONPATH=<libs>:. python3 -B -m unittest tests.test_community_mail_delivery tests.test_pr122_customer_factory_mail_1042 tests.test_customer_mail_worker_drain tests.test_email_crm_identity_mail_chain tests.test_pr122_customer_login_mail_provider_entry  # 41/41
```
libs=已验证钉死 wheels（cryptography 46.0.3+cffi+pycparser，源 community-fixed-cashier-fullchain-20261124/delta-env）解包 PYTHONPATH，无 pip。

## 3. 你侧仍需的真实绑定（本候选不含、不能自授）
- installation（6601834c-c5a3-44ba-86f6-4426ae291ea5，原号待核）↔ 本候选 source_commit 3005ca82 + manifest 725de868… + status 输出内 implementation_sha256 三元组的核签收录：由小安/安装权威在其既有通道做，不由本仓创号。
- 交付维护（a5cd5b89-8feb-4127-b42e-54eecdeb50b8）归档挂接：父主控负责。
- run-staging 接线只读 status（保持 UNKNOWN→reconcile-不重跑）：安装侧改动。
- push/CI 正式 artifact 出值后按新 manifest 重绑 TARGET_ACCEPTANCE，续 32b631 原安装检查点。

## 4. 边界（不变）
不装生产/不发码/不触 secret·真实邮箱·验证码·正文/不自动回退真 supplier/不新增端口权限/无 root wrapper·sudoers·ACL·远端绑定；LOCAL 记录不得当真实邮件收达引用；代码适配≠维护权限交接。
