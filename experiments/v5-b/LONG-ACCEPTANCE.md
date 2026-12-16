# B 长片自动换镜与浏览器验收

A 公网、服务、权限和项目未改动；无生产发布，无付费模型调用。原 B 分支 codex/v5-b-dots02-20261216 为本次唯一写入分支。

## 已实测

| 样片 | 固定测试提交 | 原 workflow 跑次 | 结果 |
| --- | --- | --- | --- |
| 原自有 80s 合成参考片，非重新生成 | 43cbdeca4800d5f48f1bed57192f0738c9a9a43b | [49765476381](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49765476381) | 通过整片上传自动检测、冻结后对照、两次真实渲染、下载 SHA、各 80s 1× ended、保存刷新及服务重启新浏览器上下文读回 |
| Tears of Steel 174–254s 实拍对话/特效段，去原音轨 | c8d5ae77f0aa7b937f020ef23d3fac0a6525e3ff | [49767775042](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49767775042) | 相同完整功能闭环通过；检测质量另列，并非零误差 |

命令：原 Ubuntu 24.04 runner 中 B_BROWSER_CHANNEL=chrome node long-browser-test.mjs；实拍另设 B_LONG_ASSETS=real-assets、B_LONG_STATE=test-output-real，并把原 long-assets/baseline.mp4 复制到 real-assets/baseline.mp4。Playwright 1.56.1 调用同 runner 系统 Chrome；Python HTTP 仅监听 127.0.0.1，Node 测试负责同生命周期启动/停止。先核 health，再由用户动作上传与点击播放、下载、保存、渲染。没有重新生成旧 6s 或 80s 夹具。

## 固定物料与字节

- 合成参考：ac20a3147e72c8cc68ba996970efe83e0702063fcaee8c86bb7e93cc02a86a41；只上传参考 MP4，未导入 B80-template.json。
- 独立替换视频/音频：97c00be534ae179013bdbdad51de7f29e556665d2521498ea65deea116198e29，来自原第二轮；未重新生成。
- 合成自动切点：5.2 / 13.6 / 20.4 / 32.4 / 40 / 50.4 / 59.6 / 71.2 秒，冻结后才对照已有真值。首切点修为 5.0 秒后保存 revision 2。
- 合成自动模板输出 SHA256：eb9c56fca6cd0ab2d8577cd459241e6ce0d762e05623d46f2064f1365640ad3a
- 合成修点输出 SHA256：b28351b923bade918295012961a9ee8e6ca202c9fbd6e46625f4ab740e30ca75
- 实拍原电影完整 SHA256：efa9062d9cdb7a338e40ad530dfdf234806743f29ae6a1a136b97ece4e588e8f，372178639 字节。
- 实拍 80s 无声参考 MP4 SHA256：43d222b47dc2c8025a3a084903acb381531286467fc0a488b06ad4e4dfcb894f，1920 帧 / 24fps。
- 实拍自动模板输出 SHA256：833360a3659ae37342f1c17cf3a552edf1e47cde924a78db5691f11e2913dcdb
- 实拍修点输出 SHA256：122ca6754d8e13f36475d4d2eb9169d90eeacd4ec936f88c7996ef9b2f0027d4
- 四份工作台输出均为 80s、2000 帧、视频与音频双轨；完整解码 exit 0。各自实际浏览器点击下载后的 SHA 与上述实际输出相同。每次 1× ended 实耗约 80.1s；未跳播或加速。

实拍切点（微秒）：[9250000,15500000,19083333,24500000,27166667,32666667,34666667,38458333,39916667,41541667,41583333,48416667,51083333,60583333,64666667,79416667]。
人工修点分证：第一次切点从 9250000us 调整到实际帧 PTS 9041667us；detectedUs 和 stable cut/slot ID 保留。保存 revision 2，刷新后与 disk JSON 相同，停止服务并重启、关闭浏览器上下文后新开仍逐字段相同。第二次输出与首次 SHA 不同。

## 检测质量，保留失败

实验算法 FFmpeg select=gt(scene,0.15)/showinfo；0.15 是本样片实验参数，不是产品默认门禁。检测只输入参考媒体，无真值或人工切点输入。冻结 rawShowinfoCutsUs 与按真实帧 PTS 对齐的 observedCutsUs 后，才读取独立真值作比较。

实拍自动切出 16 个点。对全部 1920 个编号帧的联系表逐帧视觉核对得 15 个真切点，TP=15、FP=1、FN=0，precision=93.75%、recall=100%；匹配点误差 0 帧。误切在 998 帧 / 41.583333s：997 帧已切入新镜头，998 是同镜闪光。未删除、合并或手修后冒充检测通过。真值由单个助手在冻结后标注，未经第二位人或盲评复核。联系表和标注在复放包独立目录中。

首次实拍跑次 [49766855317](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49766855317) 保留为失败：首次导出/下载/80s ended 已通过，保存修点超时。实际 project.json 中 13 个初始切点不在 framePtsUs：CI showinfo 显示舍入最大 33us。修复仅在冻结前按 FFprobe 实际 PTS 最近吸附，保留身份、检测原点、16 个点和既有保存校验；真实失败数据回归 13 off-PTS → 0。修复后完整跑次成功。

实拍参考 24fps，替换素材及输出 25fps。模板时间保持源 PTS；渲染累计边界按替换素材帧网格量化，回执 outputFrameIn/Out + outputRate 是实际输出帧区间。sourceOutUs 是按模板时长算出的目标位置，不能将其作为跨帧率源素材的精确 PTS 端点；存在小于一帧的量化差异。总长与帧数经实际探测校验。

## 原件与许可

原片官方下载：https://download.blender.org/demo/movies/ToS/tears_of_steel_720p.mov 。电影许可来源：https://mango.blender.org/sharing/ ，CC BY 3.0；署名 (CC) Blender Foundation | mango.blender.org。变更：174–254s 片段、640px 转码、去掉全部原音轨。不做人脸替换。独立发行配乐 copyright.txt 为 CC BY-ND，未作为可剪辑素材使用；本轮成片音轨只来自自有合成素材。

- 合成证据 artifact 16982497553，ZIP SHA256 d7b43ce9a65ad5ac1300fe8825f54b32a7f171c383d7016f18511969ee9b7cc3。
- 实拍成功证据 artifact 16984477064，ZIP SHA256 32581fbde269834a569ac83e010ed5c0f6b54b4ff7ef70c9da3a31ad2f41263d。
- 实拍首错证据 artifact 16984480029，ZIP SHA256 e97ed067bdeebf17aa3db908654a2c0c3a907cfdb7d1ed09089186d1981e156b。
- 记录时间：2026-12-16；成功实拍 artifact 服务创建时间 09:51:36 UTC。

## 可复放入口与未验收范围

源码入口 experiments/v5-b/workbench/long_server.py、long-browser-test.mjs；同一 .github/workflows/v5-b-shot-fixture.yml，未换安装或发布通道。交互启动：python3 long_server.py --assets real-assets --state ./fresh-state --ready ./ready.json；读取 ready.json 内 origin 后选择 real-assets/reference.mp4 上传检测。测试包 README 保留完整步骤，要求已有 FFmpeg/FFprobe/Python/Chrome 开发依赖。

本结果是隔离 CI 回归和可下载复放包，没有常驻公网 B 预览。链接/搜索、原上海 API 与原 FFmpeg 实现集成、授权流实时取帧/录制、人物与动画生成、范片学习及外部 VFR 时间轴候选尚未集中融合；不以本地素材替代这些验收。
