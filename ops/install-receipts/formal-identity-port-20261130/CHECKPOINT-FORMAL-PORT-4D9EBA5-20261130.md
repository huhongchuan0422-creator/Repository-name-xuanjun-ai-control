# 原小维01唯一安维：两件消费接线4d9eba5磁盘安装

## 签收及源码合并
23:08续令后原排障仅只读阻断已终态，无安装在途。本轮唯一carrier writer。实读PORT-REPORT，校验清单现列13项全部匹配（派单称14件，以实际清单为准），bundle verify成功；tar成员恰两runtime，逐字节等commit。原23测9+4+10复用，不重跑。
作者base3a7f6d5ff788185d139c96ecae1451e4ff5cb1f7→result4d9eba535c5267ab54c4981203b198888992e7a2。现场repo HEAD4d9，tracked clean，仅原pycache；未checkout/reset/cherry-pick覆盖工作树。

GitHub实际旧tip2ac473f7b71125a78b275d45631473d5fdfe4c6c与4d9分叉，已git merge-tree --write-tree并commit-tree创建正常双亲merge：
**9b0be4a526fcdf2ebeba34a6c4ad353735193fdf**，parents=[2ac473f7…,4d9eba53…]，tree b0bffeff526194e6289269aa486c3fabb28a1c7a。
断言merge的scripts/tests整集合与作者4d9相同，ops整集合与2ac相同；无冲突，未写业务源码。普通非强推push，23:09:25 GitHub API ref完整读回9b0be4a，保e59b/3a7/1c42全部祖先。4d9本身真实保留为merge第二parent，不冒称原分叉直接强推。

## 实际磁盘安装
命令（workspace-repair-installer）：
1. sudo -n /usr/bin/python3.11 deliveries/tc-successor-intake-20261128/install-formal-port.py > formal-port-dry.log，rc0。
2. 同命令加--install > formal-port-real.log，rc0；实际安装时间23:10:22+08。
carrier锁下全manifest1635文件核验，ADD不在disk/manifest、MODIFY前像等源码base；隔离DRY复制实数1635后才换单件+ADD。另1634文件逐hash不变（含f5/e21和排障现场原supervisor/runtime）；新manifest1636条file、唯一path。
- provenance_source：c61b07c733f48521bdc93b1ce66f0c9368958d0490270d623694254d4ba35297 → 842fe40d5a69369a2375907b00947a083d9311ada5124930c4c6f06f013fc36c。
- ADD task_center_development_identity_entry.py：原不存在 → 284a6a84b5d142c17a11bf5433076ff312dfaeac69d02d1966c5ffc56dc12f6c。
- 两件mode0644，原属主继承；manifest cb435332b2786746cebe635c3e45ad9a962614b3646bf0eb640f917a3c1ba366 → c4881ad75f3e51295f192e105c44614091ef89098ed1462853a1c6f4a0f37c63。
- current /opt/xuanjun-task-center-test/releases/1796051422-tc-formal-port-4d9eba5。

## 已装vs已加载（严格区分）
原venv无激活import source/entry/launch成功，确认mapper与entry callable、launch保e21 db_path，输出IMPORT_ONLY_MAPPER_ENTRY_LAUNCH_OK_NO_SOURCE_CONSTRUCTION。未构造HostProvenanceSource、未使用test secret/fixture、未触真实身份。
服务仍PID4058663/21:18:22，direct app+test provider，进程cwd仍原f5 release；没有重启/reload、未切unit/登录来源、不启worker。当前新mapper/entry在磁盘可导入，**正式source/mapper实例未加载，消费entry未激活**。独立sha读回两件符，f5 claim/dispatch与e21 launch SHA仍保持，health/ready200。
unit/dropins/development/dispatch配置逐件hash不变；未打开/写DB/WAL/旧FAILED、未更改owner_grant用途、origin或其他业务数据。智能排障未安装的候选仍未安装。

## 回退与source剩余
前像/manifest+checksum保护目录evidence-formal-port-20261130/before-1796051422，旧release1796048884完整保留。恢复沿原carrier锁原子将current指回1796048884，即撤新mapper/entry磁盘版本而保f5/e21，无需改运行服务或数据；若未来已激活并发生session/OAuth/任务事实则先对账，不恢复DB删除事实。
剩余仍是原source正式登记保护ref/有效原binding及本人凭据合法保管回执；issuer固定project-trust-root，anchor原ref在位，source config具体ref未交，不填假值。本次安全磁盘准备不因该缺件停工，但不把安装当正式登录。原受控producer目前仅owner_grant五字段/用途问题见B检查点；未签发/改用途。
下一原同号检查点：真实source ref到达→只构造source/受限mapper，内部验签效期/唯一EXECUTOR匹配仅回布尔→在原身份切换授权范围内加载→本人合法身份只读tools/list/task_claim_targets。自主发现领取执行回传独立readback仍OPEN，旧FAILED不重投。

## 远端增量证据
源码实际merge9b0be4a已读回；制品/本回执/安装脚本日志的后续非强推备份tip见GITHUB-FORMAL-PORT-BACKUP.json。开发本地HEAD仍4d9（本席未移动其分支/WIP）；后续须快进/正常合并远端merge及ops备份tip，不覆盖强推。密钥/真实凭据/保护备份未入仓。
两防回归MD与开发9.3在本原会话已实读；实际模型openai/gpt-6.1-sol。工具均终态，无在途安装。
