# B：同一搜索来源导出接续——本轮失败，原证据保留

代码固定 `bee5d08e7366219c10355724237df805a8119bd7`；原B分支不变。新增作业 [49789653508 / 153393657100](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49789653508/job/153393657100) 实际 FAIL。先前两绿作业49785860079/49786791684以及原搜索49783247918均未重跑。未发用户测试片、未发布、未改A/现网/权限/费用，无模型请求。

## 原制品接续与具体实现

直接沿49783247918/artifact16992062912中真实API选择过的 Commons47156154 / Clip presentazione 接续；原source-entry、project/original、冻结检测、1653个帧SHA及缩略图进入固定状态清单，未重新搜索或采帧。源作者Vic-linux，CC BY-SA3.0；原实际浏览器响应206/CORS*，ETag `1abf6b54874aea31ada1fcf43d696682`、原媒体3096562B，视频引用仍是原upload.wikimedia.org同地址，没有中继或换源。

原渲染器用自有替换基线；本候选新增按已保存来源原时序导出，绑定entry.mediaUrl、原实际currentSrc、sourceRef与许可，准备转H.264 MP4，内嵌署名/同许可/改动说明。三入口和短镜头卡保留，页面同一输出播放器和下载链接接新receipt。当前只验证到下面的拒绝；编码、元数据、下载及回播正路径均未通过。

## 精确首错

`/api/export-source` 中先用Python urllib对**同一媒体URL发HEAD**作ETag/CORS/类型核对，这一步实际上游HTTP403。B loopback接口按原异常格式返回409，UI显示 `HTTPError: HTTP Error 403: Forbidden`。尚未进入ffprobe或FFmpeg，也没有原媒体文件读取、编码输出或播放。代码中的HEAD是本候选版本核对步骤；当前失败不能证明视频GET也被拒，不能证明原浏览器许可失效，也不构成改用其他请求方式的授权。

这是本轮首次对该候选的实测；403后未再请求该媒体，没有改方法、User-Agent、代理、域名、路由或授权来重试。原WEB Clip403项没有触碰。没有把替换基线、旧成片或帧SHA拼成新成片回执。

证据包已取回：artifact16995832287，494086B，SHA256 `ebaaeb199fc62500c34e6a9c99edf9ac3384b01d1ff4d4fb6b46be489c48187b`。包内无MP4、无source-export成功receipt；project/original、冻结检测、source-entry、逐帧证据与固定原件逐字节一致。首次错误页面截图及export-evidence随包保存。新成片SHA为null，下载/1×ended为未执行。

原0切点只保留为算法观察，没有当作连续镜头真值。本轮无新导出，事后人工连续性抽检也未执行。

## 当前最小缺件与原入口

原49783247918包只保管媒体引用、许可证和画格SHA，没有保存3096562B原媒体对象；不能由哈希恢复原片。当前缺的是**同一获准媒体既有可回读对象/原受控取源句柄及其SHA绑定**，或原保管方对现有入口可用请求方式的明确已有契约证据。不要新授权、新连接、换源、绕403或再跑旧搜索。回到原B搜索/取源保管线核已有对象；不虚构已有缓存或保管人。拿到之前，本候选保留FAIL，不把本次HEAD拒绝扩写成整个来源或平台永久不可用。

## 上海三项只读结果

完整原件引用、原岗及最小非敏感回执字段见 `B-SHANGHAI-THREE-BINDING-GAPS.md`：
1. B-01 / 上海原取源维护：原 `operations/read-v5-douyin-private-probe.sh` 只给出状态文件读取逻辑，未取得指定同一抖音作品→获准源的既有回执。该脚本本轮未执行。
2. B-03 / 原人物岗、上海受控模型宿主维护：provider-contract.mjs的17/17是离线形状/相关性检验；缺本项目照片生成/真人替换的真实hostBindingRef与任务能力回执。没有因此调用MiniMax或新付费。
3. B-04 / 原范片岗、上海视觉宿主维护：vision-image-swap是真帧+手写对照、providerCalls0；原配置页模型字符串未证明多图能力生效。缺本项目已授权多图绑定或同请求真实旧回执。

没有取得这三个原运行保管者具名签收，不猜提交作者。原维护路径为原A同源 `/video-studio/v5-20261204/protected-settings/session`，源码可见manual-read/test-api；本轮未访问动态设置、读取密钥或发测试调用。三个需求全部保留，页面按缺件显示。

本轮没有在跑的CI或本地命令。后续报告/备份只记录失败和现存材料，不重跑上述拒绝。
