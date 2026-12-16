# B 新增空间诊断与真实 API 搜索验收

固定测试提交：`4e4e0743deeaea849d49e0fba41e6f3ac85a717c`；原 B 分支 `codex/v5-b-dots02-20261216`。本轮未重播旧 60/60.4/20 秒成片，未改 A、生产、授权、安装入口或费用配置。后续提交仅保存本报告、离线接口对照、备份回执及搜索按钮文案（skip CI），不将旧 CI 当该文字改动的新测试。

## 1. 搜索真实 API → 实际作品 → 浏览器读帧：通过这一范围

- 作业 [49783247918 / 153371648873](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49783247918/job/153371648873)，2026-12-16 11:13:03–11:15:23 UTC。
- 命令：`node commons-search-browser-test.mjs`。原 B 同 runner 的 loopback HTTP 与受支持 Chrome，未部署。
- 查询：Commons API `generator=search`、namespace6、`filetype:video WEB Clip`、limit3、imageinfo URL/MIME/extmetadata、origin=*。API HTTP200/CORS*；不是内置目录检索。
- 实际选中 [File:Clip presentazione.webm](https://commons.wikimedia.org/wiki/File:Clip_presentazione.webm)，pageID47156154。作者 Vic-linux，CC BY-SA3.0，[许可](https://creativecommons.org/licenses/by-sa/3.0/)。API 返回作品页与媒体 URL 绑定保存；不是 WEB Clip，也不是抖音、上海代理或人物生成。
- 原媒体 `upload.wikimedia.org/wikipedia/commons/b/b9/Clip_presentazione.webm`，真实响应206、`video/webm`、CORS*。未转代理、未更换权限、未请求原 WEB Clip 403 地址。已知失败项仍在 UI 禁用，测试也排除它。
- 浏览器自然播放到源结束，实际1653个呈现帧，1136个不同 RGB SHA；首PTS0、末PTS68,833,000us，模板end68,875,000us。quality total0→1653，dropped0，presented跨度1653，missed0。
- 覆盖标签保留 `PRESENTED_FRAMES_CAPTURED_TOTAL_DECODED_COVERAGE_UNVERIFIED`：计数相符不能独立证明源文件所有解码帧均已取到。记录的是32×18 RGB分析画格，不是原分辨率影格存档。浏览器缓存可能缓冲整片；未保存原视频文件、无原片文件下载按钮调用。
- 自动相邻 RGB MAD .15 实验阈值检测0切点，已从实际画格生成并持久化1槽模板；未输入人工切点。**没有该片盲标真值、准确率、此片渲染导出或新多镜头算法通过声明。** 页面成片播放器仍是原基线，不冒充该片导出。
- 证据包 artifact16992062912，460307B，ZIP SHA256 `40b72f4f3e6f2d8e4d82c54452e61297993572abb855a939c212e6f48a342640`。含 source-entry、search-evidence、冻结检测、逐帧SHA、模板、缩略图与最终页面截图。原片未收录；未公开发布 BY-SA 衍生成片。

## 2. f997–1000 空间/局部亮度：未达到修复验收

新脚本 `B-spatial-diagnostic.py` 只输出诊断、不编辑或筛除任何切点，不读取人工标注。64×36灰度、±1缩放像素平移（不等于原片1像素）、85%鲁棒 affine 拟合、75% trimmed残差、6×8局部亮度中位数与空间梯度余弦。没有帧号/时间特判、没有最短镜长。所有原切点保留，因此本轮不宣称新的1–2帧真跳/淡变分类器已通过；既有控制组未重复跑。

目标沿冻结机器切点16条（不重跑旧检测）：原174–254秒80秒片，1920帧，SHA256 `43d222b47dc2c8025a3a084903acb381531286467fc0a488b06ad4e4dfcb894f`。

| 检测边界 | 比较 | 最佳缩放平移 | 边缘余弦 | trimmed MAE | 亮度offset | 负残差占比 |
|---|---|---|---:|---:|---:|---:|
| 997 | beforeToCurrent | [1, 1] | -0.034271 | 8.9862 | 37.1824 | 0.1649 |
| 997 | currentToNext | [0, 1] | 0.253287 | 18.0548 | 30.8011 | 0.3775 |
| 997 | currentToNext2 | [1, 1] | 0.087914 | 31.3733 | 95.1515 | 0.4377 |
| 998 | beforeToCurrent | [0, 1] | 0.253287 | 18.0548 | 30.8011 | 0.3775 |
| 998 | currentToNext | [0, 0] | 0.760272 | 16.7400 | 47.9494 | 0.3636 |
| 998 | currentToNext2 | [0, 1] | 0.623188 | 15.9401 | 103.9401 | 0.3607 |

f997真实换镜的空间相关很低；f998允许微移后仍缺乏足够强的同景边缘支持，且随后亮度继续增强，不能仅凭正亮度跳就安全删除。所有输出 `KEEP_DIAGNOSTIC_ONLY`；`repairAcceptance=NOT_PROVEN`，候选默认false/autoApply=false。未重渲染相同切点产生新“修复成片”。

独立长片对照：同许可 ToS 完整原片中此前未标注/未给检测器真值的300–380秒。仅参考电影输入，自动FFmpeg scene>.15先冻结，80秒1920帧；36个原始候选中1个恰在80秒右端点1920，超出本解码半开区间，35条有完整前后文诊断。未将此未标注对照称为误切/漏切真值，也不据此调整阈值。它是不同原片区间的独立输入，不是另一部影片。

原完整电影SHA256 `efa9062d9cdb7a338e40ad530dfdf234806743f29ae6a1a136b97ece4e588e8f`，(CC) Blender Foundation | mango.blender.org，电影CC BY3.0。本轮只解码视频，不使用单独BY-ND原声素材。两份报告分别：
- B-spatial-target.json SHA256 `9d86b69d7385ce2d66964603e259782c23dd521564bde20f92a4fa5c6dfe5eae`
- B-spatial-independent.json SHA256 `177314aa2c0d70675be59b68c2ba6663df9f2d08df532b926e896eacb29c7180`

可重跑命令（本轮已各执行一次；无需重跑旧基线）：
```sh
python B-spatial-diagnostic.py ../v5-b-real80/Tears-of-Steel-174-254-video-only.mp4 0 80 B-spatial-target.json B-original-frozen-cutframes.json
python B-spatial-diagnostic.py ../v5-b-real80/tears_of_steel_720p.mov 300 80 B-spatial-independent.json
```
脚本导入本候选 workbench/flash_v2.py 的原 affine 函数；原FFmpeg解码必须可用；这份命令从本共享 v5-b-isolated 目录运行。现有目标切点f997/998的人工事实只用于报告解释，没有进入诊断器。

## 3. 三份成片的独立私有备份：复核既有登记，不重复上传

`B-private-backup-recheck.json`记录本轮本地实际SHA、大小、三个独立LibraryID与version0。Library工具返回三个独立个人条目；本轮未再次从Library下载远端字节，未重复播放/渲染/上传。

| 文件 | SHA256 | 独立Library条目 |
|---|---|---|
| B-Biscuit-parent-template.mp4 | `03fb71ac693ca9d46433aa5714b78cd6b9a622905edc34fbf11021a014ecdead` | `libfile_fde3_f-4a164bc086c481919c7e9741fd4762ee_10f5ec6eafd48191805bef58d20b8af4` |
| B-Biscuit-learned-template.mp4 | `8c5cf05b91348df2e0938ad401d0b90cf975981c2d9db6ceaa960d621c237aa8` | `libfile_fde3_f-444d6337348c8191a25732e3e5744e7c_10f5ec6eafd48191805bef58d20b8af4` |
| B-Biscuit-existing-animation.mp4 | `40b21e5ab8f6718504570ccf9be566e1337d3d70c4df61149ef9d08579f05eaf` | `libfile_fde3_f-820c49ff120081919a977088455bb015_10f5ec6eafd48191805bef58d20b8af4` |

署名/许可沿原备份保留：Biscuit by The Studio (thestudio.io)，CC BY4.0。前两份是按其模板用自有合成素材输出；第三份是现成已授权动画重剪，不是人物/动画生成。

## 4. 既有硅基流动相关接口：离线范围与精确缺件

原 A 静态包SHA256 `19c159fbe454cccf7fa96fc8c4b9f186a9138c703dde37c52423647cd76628a2`；只读检视 `web/v5-service-entry-ce704d83.js` 与 `web/video-ai-text-session.js`。前者已有同源 protected-settings/session 配置/测试调用及默认 `Qwen/Qwen3-VL-8B-Instruct` 模型名；模型名和配置页不是已验证视觉分析结果。

本地命令 `node v5-b-isolated/B-existing-ai-interface-test.cjs`（从共享根运行）加载原文字模块字节，不修改原函数，不访问设置、密钥或供应商。明确传入内容版本，分别调用 video-vision、person-reference-video、animation-reference-video；3项均原生返回 `AI_TEXT_STAGE_UNSUPPORTED`，网络/付费请求0。该模块只支持 script/storyboard，这不是硅基流动供应商不支持这些功能的结论。

**精确缺件：原受信供应商宿主中“获授权参考形象→新人物/动画视频”的现成生成请求/结果契约及可核执行回执。** 当前回收文件只有配置/文字候选边界，未取得该生成绑定；视觉分析真实调用也未在本轮验证。未换成 ChatGPT、未新增付费调用、未读取或导出密钥。授权现成素材剪辑与参考图生成继续分别记账。

## 本轮限制与状态

- 自动审批拒绝移除已知 WEB Clip403 项的前台禁用，原因会重新允许明确禁止的媒体重试；保持原UI限制及测试排除后继续，无需改授权。
- B 新搜索运行通过上述限定范围；闪光修复仍未通过；上海/抖音正式会话、参考图视频生成、视觉AI分析未验证。
- 无新部署，无 A 写入，无付费请求，无仍需恢复的生产执行。本轮本地进程均已结束。
