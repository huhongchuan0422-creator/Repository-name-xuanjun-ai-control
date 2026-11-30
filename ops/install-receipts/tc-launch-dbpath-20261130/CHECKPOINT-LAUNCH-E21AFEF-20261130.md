# 原430/c30f续接：e21afef单文件安装

2026-11-30 22:28:04+08实际安装。实读INSTALL addendum及20项校验全符，bundle verify成功；source HEAD=e21afef3d05eac8a3f3534dc1823793a4a337785，tracked clean（原pycache未动），不覆盖他人WIP。现场base1796044702-tc-claim-targets-f5a4284，launch前像等交付f5原件，非未知差异。原carrier锁唯一writer，限定在途安装脚本0；无并发安装。

命令（工作目录workspace-repair-installer）：
- sudo -n /usr/bin/python3.11 deliveries/tc-successor-intake-20261128/install-launch-dbpath.py，DRY第二次rc0（launch-dbpath-dry2.log）。初版安装脚本对所有相同行做replace，断言失败于取锁/现场写入前；改为仅最后一处，与实际单行diff一致，原失败log保留。未改业务源码。
- 同命令加--install，launch-dbpath-real.log rc0。

只有scripts/task_center_handoff_launch.py一件运行文件改变，mode0644保持：
bfa293933ab6be262e17ae153417298817dd68fb11ee82d70d521f52e4e01d6c → 4daa2563635ec4adf4bc95b4ec0ed00379932d1812800d3f84dc1438ee77269f。
INSTALL_MANIFEST按原结构更新：2b0ca59c3dca971930eaf8a116e7a2bc456723448d68091a28d8286ece13a0f0 → cb435332b2786746cebe635c3e45ad9a962614b3646bf0eb640f917a3c1ba366。
1635文件逐项校验，另1634全不变，包括f5 claim/dispatch和智能修复四件原现场字节。未装23315f42不同基线四件。
current原子切至/opt/xuanjun-task-center-test/releases/1796048884-tc-launch-dbpath-e21afef。

## 加载事实：安装不等于激活
无需reload/restart：实际启动仍direct task_center_app.py，该模块无launch导入，当前不是development_main入口；本delta修未来bootstrap而不是当前常驻业务执行模块。原TC PID4058663、21:18:22启动时间和旧release进程cwd保持，unit/dropins/config逐件hash相同，health/ready各200。
隔离stage以原venv真实import新launch，AST核development_main.load_host的db_path=args.db，打印STAGED_LAUNCH_IMPORT_DBPATH_WIRING_OK_NO_ENTRY_ACTIVATION。7+10已通过复用，未重测；没有把此独立import说成服务已加载新launch。
实际加载版本：direct app继续原f5 release内未改代码，launch在当前服务未激活；磁盘current已e21单件。未来经原source/mapper获准bootstrap才消费新launch。
无新unit/身份/端口，不开启模型worker；未打开/改DB/WAL、不碰旧FAILED/task/lease，不改origin。未绕source/mapper缺件，不用测试root冒正式身份；正式同号自主worker整链及HTTP发现仍未验。

## 备份及恢复边界
原完整release保留；evidence-launch-dbpath-20261130/before-1796048884另存launch及manifest前像及checksum。恢复沿原carrier锁将current原子指回1796044702，不需改当前服务或DB；若未来已激活新bootstrap则先另核新外效，不盲退数据。当前无rollback需求。

GitHub备份：22:28后已沿既有gh身份、原项目candidate/tc-producer-ledger-merge-20261117分支非强推3df3fc4→e21afef，GitHub API ref读回完整e21afef3d05eac8a3f3534dc1823793a4a337785。证明本次源码及提交内测试覆盖，不等于安装制品/回执全部备份；该项后续以同目录GITHUB-LAUNCH-BACKUP.json实际远端读回为准，不把本地bundle算远端备份。现无周期任务新增，不改原调度器。
模型runtime=openai/gpt-6.1-sol。原两防回归MD与开发9.3已于本原会话实读。所有安装工具终态。
