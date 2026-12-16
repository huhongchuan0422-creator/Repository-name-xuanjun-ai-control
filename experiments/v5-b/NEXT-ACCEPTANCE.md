# B 新实拍开关、外部流及人物/学习增量验收

本轮 A、上海正式服务、权限、安装入口与费用均未改。未重算旧 scene 基线，未重复原本机 21 帧短源。测试保持原 B 分支与同一个 workflow。

## 1. 新闪光候选在原 80 秒实拍上的真实结果：未修复

提交 a592d35dab592f7957d40224bdeb6e2e0fb3637d；[run 49773647367 / job153338502591](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49773647367)。

prepare_flash_real.py 读取固定旧原件 original.json、detection-frozen.json、materials.json，只调用新增 analyze_media，不运行旧 FFmpeg scene。候选保住全部 15 个盲复核真切点，FN=0；仍保留 FP=[998]，precision=93.75%、recall=100%。f997 真切和 f998 同镜光格均返回 KEEP_NO_STABLE_RETURN。没有加入时间特判或最短镜头限制；旧真值/原始检测记录保留。默认仍为关闭，不能签“去 1 伪切”成功。

按新增开关结果实际渲染并点击下载、80s / 2000帧双轨完整解码、1× ended 实测完成。实际输出 SHA256 833360a3659ae37342f1c17cf3a552edf1e47cde924a78db5691f11e2913dcdb。因为候选未改切点，输出与旧相同编排字节一致；不能把同 SHA 说成算法已改善。

## 2. 既有授权实拍素材：实际成片，不再只加载函数

原 person-cut.mjs 字节不变，经浏览器正常按钮调用 planPersonCut，得到 READY_FOR_RENDER 后 POST /api/person-render；服务使用固定、已知 SHA 的原授权 ToS 80s 无声参考片，不接受任意文件或命令路径。

采用当前模板前两个槽位 0–9.25 / 9.25–15.5s，替换源片段 20–29.25 / 29.25–35.5s（相对于原电影174–254s参考片）。实际 FFmpeg 编排输出：
- SHA256 a97c89276a243087a65b43f0c2b5e84aee7a1bda65374d2574b16da08557ad39
- 3005541 字节，15.5s / 372帧 / video+audio（静音轨），完整解码 exit0。
- 实际下载 SHA 一致，1× ended，15578.5ms。

许可/署名：(CC) Blender Foundation | mango.blender.org，电影 CC BY 3.0；未复用原配乐、未做人脸替换。plan 模式名仍为原候选兼容字段 reenact-live，但本例只是“既有授权实拍素材编排”，不是新实拍重演，不是人物身份替换或动画生成。槽位景别/人物匹配质量未单独验收。动画化和自有形象生成仍未签。

## 3. 范片候选：选择性采纳与真实持久化已实测

浏览器实际调用原 compareShots / saveLearnedVersion，而非只检查函数存在。基于当前真实检测模板，在明确标为人工输入的参考构图 metadata 中选择一项改进：slot-1 composition 从空值到“置中”；未声称自动从视频推断构图。

保存子版本 learned-1797416535999，parentVersion=base-r1。/api/learning-version 原子保存父/子记录到 learned-versions；服务停止、重启后同版本 GET 逐字段相同。原项目 project.json 字节未变。父子回读原件 SHA256 b2ce401111d3413693e4f96d471750ff58fd6f37872611e96d0fd64bb947967f。

这证明“比较→选择采纳→新版本→保留父版→重启读回”的闭环，不证明模型自动理解范片好在哪里，也未把学习子版自动替换现行模板。

## 4. 原 A 与媒体来源/授权边界的只读证据

固定 A 原 ZIP SHA256 19c159fbe454cccf7fa96fc8c4b9f186a9138c703dde37c52423647cd76628a2：
- app.js 的 searchRefs 只更新本地参考候选文字，无网络搜索。
- v5-service-entry-ce704d83.js 的实际配置会话路径 /video-studio/v5-20261204/protected-settings/session，采用 same-origin；宿主 request 需现有 mutationHeaders，重定向被拒。另有本机 origin http://127.0.0.1:8920 的原设置绑定。
- 这些是配置/模型会话，不是已证明的媒体搜索或分享解析代理。未调用配置端点、未读取密钥或重配原上海硅基流动 API。没有把模型凭据当成视频平台授权。
- 原 A parser/domain 仍是既有固定字节。影片 CC/人授权、媒体域名/CORS、上海宿主会话是独立依赖；不能互相代替。

仍缺的正式接点：原维护方已经获准的媒体搜索/分享解析 endpoint 合同、宿主绑定身份引用和允许的作品/域名范围；不需要复制令牌正文或新建连接。本轮没有这些实证，正式上海/抖音接通仍未签。

## 5. 原 MOV 与 Bunny MP4 的网络/MIME/CORS/编码区分

ToS 官方 MOV：
- HTTP206，可读64字节 Range，Content-Type video/quicktime，ftypqt，未见 Access-Control-Allow-Origin。
- 已持有原片 ffprobe：H.264 Main/yuv420p 视频，MP3 音轨。旧浏览器错误4不能仅凭这些证据归因音轨或容器；未绕过鉴权/跨域限制。

W3 Big Buck Bunny 公开 MP4（电影许可由 Blender 官方 https://peach.blender.org/about/ 明确 CC BY 3.0）：
- HTTP206，video/mp4，ftypisom，未见 ACAO。
- 本轮 Chrome 明确返回“No Access-Control-Allow-Origin” CORS 拒绝与 net::ERR_FAILED，随后 MEDIA_LOAD_FAILED 4。可确定这次 W3 请求的跨域读取被阻断，不能以 MIME 正确推断 Canvas 可读。
- 一个额外公开样例地址返回403，停止该地址；没有重试换身份或代理。

## 6. 真正外部公共 MP4 的第一例已通过，来源为官方 CC0

为避免冒充 CC BY 或上海来源，另选 Mozilla 官方 CC0 实拍 Flower：
https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4
官方演示：https://interactive-examples.mdn.mozilla.net/pages/tabbed/video.html
官方仓库许可：https://github.com/mdn/interactive-examples/blob/main/LICENSE （CC0 1.0 Universal）

提交 d70557cd82989cf7cd7aa4842f558667d9e6d43e；[run49774673963 / job153342031745](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49774673963)。该跑次只测这个新外部源，没有重复长片、旧短源、人物或学习测试。

正常入口：搜索隔离索引 MDN Flower→选定 workID MDN-flower-CC0→保留带换行尾码的完整分享原文→原 A 解析函数规范URL→authorized-stream-frames→实际浏览器 Canvas 可读画格→模板保存/刷新原文读回→实际替换素材渲染→点击下载核 SHA→1× ended。

实际 HTTP206，Content-Type video/mp4，ACAO=*。应用没有先保存原片文件再分析，也未代理媒体；浏览器正常缓冲本次完整1128375字节小文件（Content-Range 0–1128374），不能声称只传输部分字节或已验证大文件边传边分析。用户设备没有新增原片下载文件；CI 浏览器内部缓冲与应用下载文件明确区分。

实际帧证据：
- 150个采样/独特 RGB SHA，PTS0至4971633us。
- presentedFrames 1–150，span150；quality totalVideoFrames 0→150，dropped0；missedPresented0。
- stream-frame-evidence.json SHA256 4ceff75b6598a5f4b7b5d196fd3de98e8c0237c5bbe1a5d8b86a7b3d4e37f86e。
- 保留 PRESENTED_FRAMES_CAPTURED_TOTAL_DECODED_COVERAGE_UNVERIFIED，不能泛称任意外部流全部解码帧已经覆盖。这里只报告本例呈现计数与质量计数相符。
- 自动流 RGB-MAD 检测0个切点、一个连续镜头，未手工补点。没有证明外部多镜头分割准确率；流算法不同于本地FFmpeg scene，未混称。
- 来源 actualCurrentSrc 与索引URL、workID一致；完整原文持久化读回一致，不是平台作品身份认证。
- 实际模板输出 SHA256 b232009a132b2e2c58aa9c8f04132c951ea13585df80eb4f6f8c8311093b3eab，164604字节，5.005s / 125帧 / 双轨，完整解码、下载SHA相符、1× ended 5085.699999999953ms。输出使用独立自有替换素材，并非把原 Flower 原片下载冒充输出。
- 控制台保留未定位404与本机媒体切换/下载ERR_ABORTED，未隐藏为“全页面无错误”；外部媒体HTTP与画格读取本身成功。

## 制品与回放

- 新开关/人物/学习 artifact16985413753，ZIP SHA256 9f38c41c1d4400a93123cd30d391cbaeef82b4118b79767eea520c87d91093f0。
- 真外部流 artifact16986858402，ZIP SHA256 7d6ff6cff0e6511589aecc6e0405043b0249b4a851931f436f3339b7fd7be751，服务创建时间2026-12-16 10:26:34UTC。
- 同原B workflow；原维护/安装/权限未动。新开关跑次保留失败结论；CI任务完成不代表“去伪切”通过。
- 未新增常驻公网预览；当前CI服务器已停止。VFR泛化、正式平台取源/搜索、标签录制、未取帧时的独立手工模板新建、自动范片理解、人物匹配/新实拍/形象替换/动画生成仍未验收。
