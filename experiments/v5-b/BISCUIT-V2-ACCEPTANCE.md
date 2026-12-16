# B 60秒公开源 / V2候选 / 学习重渲染 / 既有动画验收

A、原上海正式入口、平台权限、生产安装与费用配置未改；无付费模型调用、无发布。继续原B唯一分支和同一GitHub Actions workflow。本轮未重跑MDN或旧短源；取源/父版完成后，后续作业严格从真实失败状态续跑。

## 实测矩阵

| 项目 | 结论 | 原件 |
| --- | --- | --- |
| Biscuit全片直接浏览器取帧、自动切点、60秒父版实际导出和1×ended | PASS（单独阶段） | [49777846950/job153353038964](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49777846950)；该整个作业为FAIL，原因另列 |
| V2泛化建议目标：保15真切并去f998 | FAIL；5个新增对照PASS，真切FN0，但FP仍为[998] | 同上，测试非零退出，没有改成绿作业 |
| 学习子版真实重新渲染、下载SHA、60.4秒1×ended、父版不变 | PASS（单独阶段） | [49779258162/job153357896100](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49779258162)；该整个作业因动画参数首错仍为FAIL |
| 既有授权动画按槽真实渲染、20秒1×ended、MP4内嵌署名 | PASS | [49780189065/job153361136397](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49780189065) |

不能把最后动画作业绿色归为V2通过；两个失败作业及错误原件全部保留。

## 公开长片的出处、实际入口与版本

Biscuit by The Studio (thestudio.io), CC BY 4.0。
官方页面：https://www.thestudio.io/osvideo/ ，明确允许电影和源文件的再编辑，并给出上述署名。
官方发布仓库：https://github.com/dlaneycreative-design/studio-open 。
发布固定提交 6f2e628d62a7a4f7ce57617554e4d2a4e1e499f9；电影Git blob 3a68959abee7209e94d3bf8b087ab12ee0c623ba，12354086字节。

用户给定/原站同款 %40main URL实际返回400。它是CDN版本分隔符编码问题，不是授权拒绝；同一CDN改用标准@main后Range返回206、video/mp4、ACAO=*。未换身份、连接或中继。

原分享原文和原A解析得到的 canonicalUrl 保留 %40main，不偷偷覆盖用户输入；另存 mediaUrl、resolution，在同CDN固定到上述发布提交：
https://cdn.jsdelivr.net/gh/dlaneycreative-design/studio-open@6f2e628d62a7a4f7ce57617554e4d2a4e1e499f9/biscuit/biscuit-from-stray-dog-to-superhero.mp4

浏览器实际网络返回206，Content-Range 0–12354085/12354086，ACAO=*、video/mp4，x-jsd-version为固定提交。应用没有先保存完整原片再分析；浏览器这次确实缓冲了整个12MB小文件，不能说只传部分字节或据此证明任意大文件边传边分析。应用/用户文件区没有另存原电影；保存的是画格证据、缩略图及新的导出件。

WEB Clip只做候选核查：Michael Kleiman，原页https://commons.wikimedia.org/wiki/File:WEB_Clip.webm 标CC BY-SA3.0。媒体原入口返回403后停止；没有读媒体、派生或公开其视频，不借中继绕过。它的真人长片取源未通过，不能由Biscuit动画替代签收。

## 60秒真实多镜头输入与父版

脚本 biscuit-browser-test.mjs，通过搜索隔离来源索引→选Biscuit-Studio-CCBY4→完整分享原文→原A parser/domain→实际发布流→页面镜头条。不是上海/抖音搜索接通。

source-offset=41016us；实际媒体PTS从41016到59999349us，模板减去该偏移后0–60秒。1440个采样画格，presented span1440、quality totalVideoFrames 0→1440、dropped0、missedPresented0；通用状态仍保留 PRESENTED_FRAMES_CAPTURED_TOTAL_DECODED_COVERAGE_UNVERIFIED，不宣称任意流全解码覆盖。

自动RGB-MAD冻结切点：10000000/20000000/30000000/40000000/50000000us，对应6个10秒槽位；每个切点均来自实际媒体PTS。输入没有人工点位/既有模板，代码没有每10秒切分规则。这个源自身为六段成片；未另做独立全片盲标准确率统计。
stream-frame-evidence.json SHA256 bbf87f48225037a43abe1d7c950639b0e5dfe470cab82ebcb03305001a718071。
父版导出：
SHA256 03fb71ac693ca9d46433aa5714b78cd6b9a622905edc34fbf11021a014ecdead
60s / 1500帧 / video+audio，完整解码exit0；点击下载摘要相同，1×ended已实测。输出用独立自有替换素材；不是把原Biscuit下载冒充新输出。景别/构图/人物自动匹配质量未在本轮签收。

## V2：候选建议有泛化条件，但目标失败

代码 flash_v2.py / test_flash_v2.py，提交5bb54dd44ba9be99bdd8a6478187b95220e74654。只读旧冻结scene边界，未重算旧检测。采用亮度仿射归一化、正向局部叠加残差、背景边缘方向一致性与相邻变化强度；没有时间戳特判、镜头最短秒数或自动应用。

新真实编码对照：持续曝光、局部亮叠加、1帧真跳、2帧真跳、明确淡变，5/5 PASS；真快切和淡变边界均保留。
原实拍：TP15、FN0、FP=[998]，目标status=FAIL，测试退出1。f998记录：
背景边缘余弦约0.69847，背景支持约52.56%，负残差约37.15%，光度RMSE约19.09，未通过几何/光度置信条件，结果KEEP_UNCERTAIN_OR_GEOMETRY_CHANGE。没有为了去掉它放宽阈值。f997真切保留，旧误切报告未改。
enabledByDefault=false、autoApply=false；没有新增前台门禁或开启全局默认。

## 学习：从持久子版到真正新输出

原 compareShots/saveLearnedVersion 实际执行，人工明确选择第一槽10→10.4s；AI自动分析仍未调用/未验证。
child=learned-1797417943708，parent=base-r2。
首次子版渲染暴露旧函数签名错误“render() takes 1 positional argument but 3 were given”；修复为原runtime闭包render(derived)，版本读回通过正常UI下拉框/按钮，不注入假身份。

从run49777846950/artifact16988663132固定真实状态恢复，逐文件SHA验证；没有重取原片、重渲或重播父版。
学习子版实际输出：
SHA256 8c5cf05b91348df2e0938ad401d0b90cf975981c2d9db6ceaa960d621c237aa8
1998774字节，60.4s / 1510帧 / 双轨，完整解码exit0，下载摘要一致，1×ended 60496.69999999998ms。
新输出SHA与父版不同；父版project.json和MP4字节均未变，已断言。修改后的输出边界为10.4/20.4/30.4/40.4/50.4s，原detectedUs保持10/20/30/40/50s，源检测与输出编排时轴分离。不是只下载JSON或仅改变摘要文字。

## 动画：已授权现成素材，非参考图生成

原 planPersonCut mode=replace-animated，kind=animated-footage；源为同一固定发布版本Biscuit。按实际前两个槽位：
slot-1 源0–10s→输出0–10s；
slot-2 源10–20s→输出10–20s。
FFmpeg直接读该合法公开固定URL做渲染，不经代理，不调用生成供应商，不把参考图或自有新形象生成当完成。

动画首错是新增MP4署名参数格式（-metadata必须用name=value），已修正；实际FFmpeg/FFprobe聚焦参数核验后，仅补跑动画，不重复源、父版、子版或V2。
最终：
SHA256 40b21e5ab8f6718504570ccf9be566e1337d3d70c4df61149ef9d08579f05eaf
5071793字节，20s / 600帧 / 360×640 / 双轨（原声移除、增加静音轨），完整解码exit0；同SHA下载、1×ended 20103.399999999965ms。
MP4 comment/copyright内实际嵌入：Biscuit by The Studio (thestudio.io), CC BY4.0、许可URL及改动说明。分发/再用请保留署名与许可；不是新角色/身份替换、不是参考图生成，供应商可用能力尚未验证。

## 固定制品和命令

- 首轮：代码5bb54dd44ba9be99bdd8a6478187b95220e74654；python3 test_flash_v2.py（目标FAIL）、node biscuit-browser-test.mjs（父版阶段完成，子版签名首错）。
- 子版续跑：3abf11a3f6e27598428051b1b764ff20ec2c897b；node resume-biscuit-test.mjs（子版通过，动画署名参数首错）。
- 动画最终：f80c20f3422c822e6f377b863a1e0c5aa99005f7；node animation-only-test.mjs，PASS。
- 沿原ubuntu24.04/Playwright1.56.1/系统Chrome/FFmpeg工具链；未添加新安装通道。
- 首轮artifact16988663132，ZIP SHA256 cbaa16bd15f226d3447408ed7f88e4e6f63cd21ad29bbd437aeb8cfbc60e8f3b。
- 子版artifact16989730794，ZIP SHA256 e47b8e1012dc600d7fadd707f8493d926c99b03bb71fbd86eb4e5c8ec3c06a4d。
- 动画artifact16990760805，ZIP SHA256 434243587d3af971ce5a6fe32c5dac4a275d83e2137e46c373b3686062210bca；服务创建时间2026-12-16 10:57:39UTC。
- 首轮固定状态来源、每个文件SHA及许可均保存在resume-biscuit-fixed-state/FIXED-STATE-MANIFEST.json和CREDITS.md。没有用人工伪造状态代替运行原件。

尚未通过：f998修正、任意流/VFR全帧覆盖、公开长实拍源WEB Clip、正式上海/平台搜索取源、自动范片AI分析、人物/景别自动匹配、参考图到新形象/动画生成。当前无常驻公开预览，CI服务器均已停止。
