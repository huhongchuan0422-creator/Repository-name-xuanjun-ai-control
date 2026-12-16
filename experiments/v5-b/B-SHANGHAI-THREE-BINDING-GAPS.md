# 上海原链：三项只读首缺件（不发请求、不重跑）

本轮只读原上海基线 `2d75503bc0bb43f87a50b9e9c0138c2d058756f1` 的仓库文件、原A静态包SHA256 `19c159fbe454cccf7fa96fc8c4b9f186a9138c703dde37c52423647cd76628a2`、原B03/B04候选。没有执行这些运维脚本，没有读生产配置/密钥、重演登录、探测受限媒体或调用模型。未取得原上海运行宿主的本项目动态回执；配置代码/检查脚本不代表当下配置已生效。

| 原岗 | 可转交的原入口/原件 | 第一个精确缺件 | 只需原保管方返回的非敏感信息 |
|---|---|---|---|
| B-01 原取源岗／上海原取源维护 | 原 `operations/read-v5-douyin-private-probe.sh`，仅只读了代码。它引用 `/var/lib/xj-v5-douyin-private-probe/{status,bytes,sha256}`；原 `xj-v5-douyin-reference-source.socket` 与 `xj-v5-douyin-reference-egress.service` 只是脚本中的定位名，未查运行状态。 | 缺“用户指定同一抖音作品→原获准源”的现存回执；代码即使写有OFFICIAL_MP4也未绑定当前作品，不足以证明。 | 已存在的作品source_ref/作品ID关联、原许可/获准读取引用、源对象引用/哈希、既有回执号与时间。只返回已有记录，不新运行探针、重试403或授权。 |
| B-03 原人物岗／上海原模型宿主维护 | 同云 `v5-b-people-candidate/provider-contract.mjs`；17/17是离线契约。原A同源 `/video-studio/v5-20261204/protected-settings/session` 只读源码可见 `connections.manual-read-api` / `connections.manual-test-api` 配置接点；本轮没有调用它们。 | 缺本项目“照片/获准形象生成视频或真人替换”真实受控宿主的既有能力绑定。候选里的MiniMaxAI/MiniMax-H3及/v1/video/submit、status只是待绑定请求描述，不是当前可用性证明。 | 原projectId、opaque hostBindingRef、providerId/modelId、已允许taskKind/模式及既有绑定回执；若已有执行，只回generationId/requestId/状态与非敏感结果哈希。不回token、密钥、计费配置或授权链接。 |
| B-04 原范片学习岗／上海原视觉宿主维护 | 原A同一protected-settings/session配置入口；原静态默认模型字符串 `Qwen/Qwen3-VL-8B-Instruct`。同云 `v5b-learning-role/vision-image-swap.mjs` 和 evidence 记providerCalls=0、providerVisionResult=NOT_TESTED。 | 缺本项目已授权多图视觉hostBindingRef，或同一项目/同一输入请求的真实旧回执；两个真帧+手写对照不能替代。 | 原projectId、hostBindingRef、实际视觉modelId、允许多图的能力回执；若旧调用存在，只回requestId、输入帧哈希/次序与响应绑定摘要。不发新调用、不更换模型、不新增付费。 |

原文件引用：
- [B-01原读取脚本](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/blob/2d75503bc0bb43f87a50b9e9c0138c2d058756f1/operations/read-v5-douyin-private-probe.sh)
- [原上海交接基线](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/tree/2d75503bc0bb43f87a50b9e9c0138c2d058756f1)
- [六岗原台账](https://github.com/huhongchuan0422-creator/codex-handoffs/blob/afb267b9ae712b99395e9931d368e5a0e15568e5/v5/2026-12-16-b/README.md)

现有可读回执未提供这三个原运行保管者的具名签收，所以不猜提交作者或把静态脚本作者当维护人。转交归属固定为台账原B-01/B-03/B-04，不重派。需求均保留；这是待补既有绑定证据，不是下线需求、重做预检或要求安装/提权。
