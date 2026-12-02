# Owner06:03原任务隔离依赖修复
实际首步2026-12-03 06:04:42+08实读原候选requirements-authority.lock、producer-test-assets/controller.py及runtime-files.sha256。同原会话/任务，不另writer。若干Code Mode语法错误均未dispatch，修正后才运行工具。

## 原依赖可否复用
当前获准隔离runner=/usr/bin/python3.11，3.11.13/CPython，SOABI cpython-311-x86_64-linux-gnu，x86_64，与同项目_cffi_backend标记匹配。原runtime-files.sha256 221项逐项全符。**但原deps实际导入cryptography46.0.3，不等requirements-authority.lock的42.0.8**；cffi2.0.0/pycparser2.23。第一次锁版本assert失败，不能用哈希全符冒版本匹配。因此原deps没有拿来跑首单，未复制保护venv、未跨ABI。
controller.py已全文实读：固定离线HTTP公共投影观察器，/work解包、demote、loopback服务、TEST_ONLY public contract，不是派单runner。本轮不运行controller，不写canonical。

## 明确隔离依赖修复及第一检查点
仅在本目录site新建隔离依赖target，不建venv、不改系统/site或服务venv、不改身份ACL。系统Python无pip；主机pip3实际为旧Python3.6/pip9，轮包解析失败两次（原标签与ABI3标签日志保留），没有安装动作。改用**主机系统自带**/usr/share/python3.11-wheels/pip-22.3.1-py3-none-any.whl由同一Python3.11运行，不来自其它项目，不升级主机pip。
锁定cryptography42.0.8下载成功。初次下载器自动解析cffi2.1.1/pycparser3.12只下载未安装，保留wheels不删除；为避免无关升级，实际安装明确固定同项目既有传递版本cffi2.0.0/pycparser2.23。crypto轮包cp39-abi3-manylinux_2_28_x86_64与本runner兼容；cffi轮包cp311，未强导异ABI。
install.log/report实际成功：cryptography42.0.8、cffi2.0.0、pycparser2.23。包下载摘要在install-report.json，实际site全文件哈希在RUNTIME-PINS.json。
06:07:23实际import两模块、Fernet加解密探针成功exit0：来源均本隔离site；crypto init SHA8953e50655d64c9ca215e45e77171b30f8721c1df8be238cd7477bdaf1a75ae1；_cffi_backend SHA812107bf4eef2162f6e8adffb62c367bfac9cd31acdf5356dbee772b42765f67。完整ABI/锁hash/版本/来源见IMPORT-RESULT.json。没有输出随机key/token。

## 同原固定d3断点续跑
原isolated-first-0530/PIN.json 206文件逐项assert匹配；不改源码/旧日志。普通xuanjun_dev同宿主、同/usr/bin/python3.11，PYTHONPATH仅隔离site+原d3副本scripts/tests，-B/不写pycache。实际nimble-reef运行，日志D3-RETEST.log：
- 派单/worker/ledger exactly-once ERROR：test_registered_dispatch.py45 → task_center_mcp.py364 TASK_CONTRACT_UNKNOWN。
- 原结果恢复→独立角色审查→accept：ok。
- 重复accept审计/attempt仍1：ok。
三项1.936s，整体exit1；测试外层采集进程exit0不等测试通过。仍2/3合成测试通过，真实首单未闭环。
已知实际原因：旧RegisteredDispatchTests构造缺当前dispatch要求的host_config/host_identity。交原c30f沿原父桥核最小测试/合法入口delta；本席不编合同、不删鉴权守卫。不是依赖仍缺，也不重新等runner。原审批不应被新增功能门禁替代，本轮只原3例。
TestTenantAuthority/TestOnlyExecutor、LocalFixture/LocalProviderBoundary及qa/security/acceptor均替身；不是本人真实Agent接单/协助/正式权限。每个恢复case独立临时库，不拼一个任务。真实Agent接单/关联协助/同任务闭环仍NOT_RUN，无业务task/request ID可伪填。

## 正式原路与边界
本轮不重试正式venv/state受拒目标。此前05:51已沿最后成功原controller实证合法可用，state formal_enabled=false、launch未激活，详REPAIR-ENV-0550；不将早期普通shell exit126/EACCES继续当当前controller失效。当前新修的是无权限依赖的隔离分支，不因此改正式服务。
无live restart、正式DB/WAL、旧FAILED、用户账号、外部业务发信/部署/权限写。包下载仅软件依赖获取，不发业务请求。原任务OPEN，小验独立同版验收未开始，模型openai/gpt-6.1-sol。所有工具终态；真实首单尚未验收。

## Owner06:07合并只读结果
06:09:01 systemctl非秘密投影：PID4058663/start未变、observer_flag=true、interval300。内存模块SHA未探测，不能用磁盘current d3代已加载。runpack3原远端回执c08a7b9保delivery7eafd及677源码bundle，原收据可读；本轮备份时核其祖先关系。未安装/加载runpack3、不重启、不重试已拒目标。
本轮同版d3源码未见注册路由字面量，当前启动argv无mailer/smtp/email/registration选项；这两个静态/argv布尔false**不是**transport不存在结论。当前真正注册→mailer配置保护ref仍未定位，本岗承认是配置交付未完成；transport_bound、隔离scope、测试收件许可均UNKNOWN(null)，不能编false/true给邮箱执行。只读证据OBSERVER-MAILER-READONLY.json；无需原aa281重查旧回执，暂不可据此发信。
