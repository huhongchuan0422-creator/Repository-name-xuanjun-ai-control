# FI-TC-COMPONENT-ASSEMBLY-20261205-0842 实际前像适配

原任务：FI-82B-20261204-194631-INTAKE；Owner08:41中心组件接入。仅原82b维护writer安装，开发只交制品。本交付不新建任务/系统/队列/审批，不操作运行中心，不复制合成账本。

## 版本与唯一必要差异
base为08:42冻结实际release1796410836-tc-role-oauth-65e3c53，不把portable旧supervisor冒现场。HANDOFF-5F9来自SHA9c1785c0ad18d86d55ddeffd8f5d04cbd8d7e979ca44cf716eea2b2da628ca30的原前像包。

- supervisor：只改due_outbox/outbox_result两处，排除fault-intake-pending控制marker普通投递并沿ticket+refs闭环；续签renew_development_authority逐字节保留，其余方法/文件区间逐字节保留。
- runtime：冻结before恰等原677保现场合并基线；复用已验的global tick、observer.tick恢复调用和fault_intake_recovery方法。其余原函数AST不变，保received-alert/alerts-only。
- ADD原固定fault_intake.py（1ff新增多点接口、原登记恢复前缀不变），完整SHA5cceb648f30fafd7b6efee01c7c3fcf8ff8ef0ff20cbdc917126e895dbf97798。不是旧package3的1bb模块。
- app完全不改，完整SHA6635bf221a909232dcc60921098ca785502c668929248b68c1a8ccc16fb02ed5；c30f fixed import、OAuth、邮件/续签等在途成果不覆盖。没有新增schema、配置字段或系统依赖。

ADAPTER-MANIFEST.json逐件列before→after完整SHA；payload/scripts三件是上述实际组合结果，不是旧supervisor整件。tc-component-live-adapter.patch仅三件差异，可在原维护隔离stage原现像上git apply --check后原途应用；完整after文件仅在before精确匹配时作为同版发布输入，不能拿旧677 supervisor直接换现场。

## 最小受影响核验（开发已完成，不是现场验收）
09:00:54+08构建exit0；冻结前像SHA匹配；实际三文件副本git apply --check=0，应用后逐件等payload；app字节不变；supervisor除两处外所有字节不变，现场续签方法SHA0364d39c8f69a58601fee9214613e0fc5502131f97d1853f261a0a03fe25493a不变；runtime仅tick/CorrectionObserver.tick改变和新增recovery；三件语法compile通过。未运行旧12/10/8套、FI夹具或ledger操作。旧同fault/readyz/回退证据复用；本次接入随任务中心原单自然联合验收。

## 原82b安装/加载
1. 沿原carrier和唯一writer核目前实际三件before仍等manifest，保当前release/manifest和必要受保护恢复点。若运行版本已变，只回新差异让本原writer续适配，不覆盖新成果。不是让维护重查08:42已证现场。
2. 在原release stage应用该补丁/三件输入，原发布工具按实际SHA生成对应manifest，其余文件/配置字节保留；不原地改canonical，不复制本次合成ledger，不改db参数/身份/模型/MCP开关。依赖仅Python3.11标准库与原task_supervisor；不pip、不新unit/端口/namespace。
3. observer原已300秒，保持现值，不加新开关。app.service_actions→observer.tick→recovery是常驻import，沿原TC加载入口必要加载一次，回实际release/PID/模块SHA及health/ready和observer intake_recovery读回。只有完成这些才能称本次接入实际加载；开发适配通过不是安装已成功。
4. recovery是REGISTER_ONLY_NO_EXECUTION：原账本既存durable FAILED可自然登记ticket/marker/refs，确有正常canonical恢复写面，但不claim/dispatch/replay/执行修复、不改origin；不播种旧FAILED或为计数重投。保持新多点apply/retest/rollback回调未自动全局启用。后续随TC获准真实任务自然故障/阶段/回读联合验收，不单独重跑FI夹具。

## 回退
沿原carrier只恢复本轮release/manifest及两MOD文件前像，fault模块原来缺失则恢复缺失状态；沿原服务必要加载。完整before SHA在manifest，续签现场前像保留。保已登记故障ticket/marker/refs，不回滚旧DB覆盖历史；不以代码回退重投外效。安装、加载、自然恢复/联合验收、回退状态各自据实回证，不用工具成功冒整链PASS。

## 状态
开发适配交付完成；唯一现场未完点为原82b接装/加载与TC原任务联合验收。本席未触现场服务/配置/DB；没有再次索前像。GitHub本次交付远端核收另列，不把本地commit/制品当远端收到。
