# B 闪光候选与三入口增量验收

固定分支 codex/v5-b-dots02-20261216；A 未改动，未发布、改权限、付费或调用上海未授权服务。未重放原 6s/80s 长片基线。

## 原通道实测

- 闪光候选提交 a820c9624f7f99d77f128dc0ee5edb7479964e96，原 workflow 跑次 [49770332959](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49770332959) 成功。6 组全新、自有、实际 FFmpeg 编码的短片正反对照。
- 三入口提交 7052a539005d2dd39dea33f891e83e733d900ebc，跑次 [49771191235](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49771191235)，job 153330112618 成功。命令 python3 test_flash_candidate.py flash-test-output；原同 runner Playwright 1.56.1 / 系统 Chrome 下 node entry-browser-test.mjs。没有重新运行 long-browser-test.mjs。
- 成功表示隔离入口与已列路径通过；外部平台取源/搜索单独列未验，不能据 workflow success 计为正式平台通过。

## 可选闪光纠正

flash_candidate.py 默认关闭。采用前后稳定画面、回到相同几何/色彩结构、正向亮度瞬变和内部画面几何一致作为证据；低纹理、没有稳定返回等情况保留原切点。8 帧是实验性闪光返回搜索窗口，不是镜头最短长度。没有任何具体旧时间点特判。

原始 detection-frozen.json 和 rawCutFrames 保留，建议另记 flash-candidate.json；只有上传新片时明确勾选才使用 proposedCutsUs。stable cut ID 和 detectedUs 由保留的原始切点定位。不覆盖旧实拍误切报告，不声称旧 998 帧已修复。

| 新对照 | 原 scene 已检出帧 | 候选处理后 |
| --- | --- | --- |
| 单帧亮闪 | 10 | 空；另从实际帧找到 11 返回，不要求返回已被 scene 检出 |
| 三帧亮闪 | 10,13 | 空 |
| 单帧真实 A→B→A | 10 | 保留 10 |
| 两帧真实 A→C→A | 10,12 | 保留 10,12 |
| 持续明亮新镜头 | 10 | 保留 10 |
| 真切后紧接亮闪、前方不稳定 | 10,11 | 保留不确定项 |

已知边界：原 scene 对单帧 A→B→A 的返回点 11 漏检，本候选没有修复该漏检。额外分类器负控输入独立已知边界，验证不误删 1/2 帧真快切；报告明确区分它与实际 scene 输入，未将真值传给 scene 检测器。这里只证明这些对照中的已检出真切点未被误删，不能泛称所有快切已完整检出或所有闪光都已消除。

新单帧对照 MP4 SHA256 8f31a1d869827e730100aebcdcffd4b5177b764aab7d7ed8451ad61415eef9d2。本地上传 UI 勾选纠正后，原始 [1000000us] 保留于原件，有效模板切点为 []。

## 三入口与来源

1. 本地：原工作台上传媒体→实际 scene 自动检测→可选纠正→镜头条和模板。新浏览器实测了该勾选路径。
2. 链接：实际调用未修改的 ShiliuDraftSession.parseReferenceVideoLink，再调用原发布 bundle 中 src/domain.js 的 validateReferenceLink；完整台湾分享文本（含换行、尾码）原样保存，规范 URL 单独存，刷新读回完全相同。只解析/保存不算作品媒体取源成功。与选中 catalog URL 不符时清掉该 catalog 作品关联，不能沿用旧作品身份。
3. 搜索：对真实隔离素材目录按文字查询并选取来源。目录分别标出自有对照和 Blender 官方影片，保存来源/许可引用。原 A 静态页面搜索展示虚构候选，当前没有可调用平台搜索契约；本次没有冒充抖音/商业平台搜索。

A parser 字节 SHA256 0569eb2dd810d043a1c7afb24c21c8b1bf45079264f14afa4aff49a43fa0c041，与 5210e83e1aa49189026c7c1a89b0f3dd03b0ebda 的 operations/deploy-v5-share-format.sh 目标指纹匹配。来源是先前已核 A 原 ZIP（SHA256 19c159fbe454cccf7fa96fc8c4b9f186a9138c703dde37c52423647cd76628a2），没有执行 A deploy。vendor/local-modules.js SHA256 d78a250c7714a6accb052dbef60491dac63559bdec99e29821e858411d7f3c53；其自身注释说明这是已发布保留模块的本地支持契约，不是外部 API 或恢复的历史 domain 源码。

## 实际流画格与输出

浏览器 HTMLVideoElement 从给定 URL 播放，requestVideoFrameCallback + Canvas 直接读取每次呈现画格；不是先下载完整原片再分析。逐帧存实际 mediaTime、presentedFrames、RGB SHA256；服务器复核收到的 RGB 字节 SHA，另保存 sourceUrl/currentSrc、媒体 PTS、源起点偏移。captureElapsedUs 保持 null，未混入媒体时间。

同 runner HTTP 自有对照片：21 个画格，PTS 0,100000,...,2000000us，presentedFrames 无缺口。这个已知 10fps/21 帧对照的实际记录覆盖全部 21 帧；通用流返回值仍明确标记总解码覆盖未验证，不能据此保证任意流/VFR/高负载时每个解码帧均被捕获。流分析采用独立实验 RGB-MAD 检测，不假称原 FFmpeg scene 算法。流闪光纠正尚未串接，本次可选纠正为本地上传路径。

实际流模板保存 revision 2、真实渲染、点击下载 SHA 一致并 1× ended：
SHA256 89484583504ce8280a2688e236597a1dfc0feaa5a7445bbe5565318955b596dc；92459 字节；2.1s、52 视频帧、视频/音频双轨。模板替换素材来自原自有 97c00be5…198e29，原流与替换输出分开记录。21 帧输入为 10fps，输出采用替换源 25fps 网格量化。

外部官方 MOV 单独实测：https://download.blender.org/demo/movies/ToS/tears_of_steel_720p.mov，申请读取原片 174–176s。实际首错 MEDIA_LOAD_FAILED 4，未取得可读画格；没有证据把原因定为 CORS、编解码或某一网络层。未做代理、服务器抓取、换身份或授权绕过。此项未通过，不能以本机 HTTP 成功代替。

三种模式独立：authorized-stream-frames / authorized-tab-capture / manual-allowed-view。分頁錄製路径仍是未实现状态，未伪称已经录制或取得授权；手工模式不调用取帧。需要原维护方提供的最小缺件：原上海正式取源/搜索的已获准可调用契约和连接身份引用（不提供令牌正文）；或原既有授权的、浏览器实际可读的播放流引用。当前没有这些证明，不重配连接。

## 其他候选与未签收

person-cut.mjs 原 SHA c24da349c6d677bad45c2f1de2123d260d7f04c44f2bd328b28df7509cb5edf7，template-learning.mjs 原 SHA 4f961f1958e50e56542a04167fdb1b3b3342f037733f5bb6a30c8d480e7f8e3f，字节不变接入浏览器模块接口；新浏览器确认 planPersonCut / compareShots / saveLearnedVersion 实际可调用函数已加载。尚未在此工作台完成真实人物渲染、动画生成或学习子版本持久回写，未签为这两用途验收。首屏保留镜头条/模板与三入口，三用途文案保留，没有新增封面/长剧情流程。

证据 artifact 16985151368 ZIP SHA256 ce294f4c4ac1fef3365669eddeaacd366e84bbddd67f957ae6440beb4ac1e21c。
证据 artifact 16985179111 ZIP SHA256 c7717536deb13edc10c862704ba5fe0b7f0743dacffae82cf6536be7aa55a188，服务创建时间 2026-12-16 10:08:11 UTC。隔离 CI 服务器已停止；无新常驻公网预览。
