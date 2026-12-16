# B 短交付清单：本地双文件合成可用，在线处理受限保留

固定实测代码 `cf1d8d3c6a4f8a5adea28ed6dac77d2d445d08d3`；[作业49792314600 / 153402774864](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49792314600/job/153402774864)。**本地合成单项PASS；不同Commons作品停在处理端403，整次作业FAIL。** A/现网/权限/费用不动，未发布、未发用户测试片、无模型调用。

## 字段 → 实际可点击 UI

| 保存字段 | 原工作台控件 | 本轮真实验证 |
|---|---|---|
| source-entry.workRef / rightsRef / originalShareText | 完整分享原文 `#source-share`、来源状态 `#entry-status`；链接 `#source-link`、搜索 `#source-search`、本机参考片 `#reference-file` 三入口仍在 | 主用例直接恢复已保存Clip presentazione作品/许可/模板，不重搜、不重试受限原件。 |
| timeline.cuts / origin / detectedUs | `#new-cut-seconds` → `#add-cut`，再 `#save` | 原raw0点不动；明确手动编排34秒分槽，2槽34/34.875秒。manual点detectedUs=null，不冒充原片换镜或真值。 |
| materials[].fileName / sha256 / label | `#replacement-files` 可多选 → `#upload-materials`；逐槽 `#material-1`、`#material-2` | 两份真实不同MP4上传，逐槽明确选择；不是同一基线文件的不同范围。 |
| materialsBySlot | 每槽“点播所选素材” → `#save` | 点播实际上传文件；保存重启后选择和文件均读回。缩略图也从所选本地文件生成。 |
| render.slots / sourceSha256 / credit | `#render` 按已保存模板合成 | 实际读取所选两个文件；音轨沿自有AAC基线，不使用参考原片声音。无自动换源或假成功。 |
| output.url / sha256 | `#download`、`#play` | 浏览器下载同件SHA，1×0到ended68.88秒，1722帧；全解码0。 |
| restricted-sources / source-access-status | 受限搜索项和 `#entry-status`；原源导出接口保留明确拒绝 | 旧WEB Clip、Clip presentazione不重试；新Felix处理端403后停止，允许用户明确选择自己的本地素材另作合成。 |

这些是原B同runner loopback HTTP页面真实点击结果，不是静态mock按钮；页面截图在CI制品 `multifile-output/two-file-ended.png`。未提供常驻对外URL，也未把已结束CI的临时端口当活入口。原B保管方可按原long_server.py入口恢复制品中的multifile-output状态；源码和实际材料均可回放，不需要新连接/供应商。

## 可复用材料与实际成片

`B-owned-local-materials-package.zip` 含两个已自制的80秒/2000帧文件与材料声明：
- owned-geometric-A-80s.mp4，977717B，SHA256 `ac20a3147e72c8cc68ba996970efe83e0702063fcaee8c86bb7e93cc02a86a41`。
- owned-geometric-B-80s.mp4，2889064B，SHA256 `97c00be534ae179013bdbdad51de7f29e556665d2521498ea65deea116198e29`。
- 输入包3497117B，SHA256 `0ccffb88f8baeb379a16dbdf64ff2ceff9353d4c83a1a4118d7ac2c4ff9fe320`。

新成片1914453B，68.88秒/1722帧，video+audio，SHA256 **`bfa87b2a35492ce4ea26a4761a4384036e322bc8523e9be8ae0865964de7ca08`**。模板时长68.875秒映射25fps输出为68.88秒，差5ms。1×完整ended耗时68963.5ms；下载SHA=页面SHA。原source-entry/original/frozen证据逐字节不变；本地合成用例浏览器外部请求0。

取实际输出两槽中帧核源：17秒与A对应图像MAE0.00423，与B错源MAE93.453；51.4375秒与B对应MAE0.04232，与A错源MAE93.322。这证明画面来自两个输入，不只改变文件名或回执。音轨沿原自有基线，来源明列，不宣称保留各输入音轨。

模板参照是Clip presentazione，Vic-linux，CC BY-SA3.0，原作品页和同许可URL保留于项目/内嵌copyright、license、comment及回执；实际画面来自以上自有文件，未含参照片或声音。此成果是按保留模板的新素材合成，不是原来源重剪。未将0检测点视为连续镜头真值。输入包权利声明仅指本项目自制素材，不冒充参照作品授权或照片生成。

## 不同作品：首次拒绝即停

同一Commons API只查一次“Felix Nartey”，选真实page54936865 / File:Felix Nartey - clip.webm，Ruby Mizrahi / Wikimedia Foundation，CC BY-SA3.0。浏览器实际读416个呈现帧，0报告丢帧/回调缺口；首PTS0.003秒、末17.295秒，归一模板17.334秒，冻结检测0点且准确率未验。覆盖仍标PRESENTED_FRAMES_CAPTURED_TOTAL_DECODED_COVERAGE_UNVERIFIED。

处理端来源绑定HEAD首次返回HTTP403，状态STOPPED_NOT_COMPLETE；没有再试方法/地址/代理、没有来源重剪或自动改成本地素材。原作品、许可、模板和首次错误保留，UI明确提示由用户选择有权本机素材。此片的处理端与原源导出均未通过，不把浏览器读帧当服务端可取。

原两件403从未请求。新受限记录追加到原两件之后，保留首次阶段与作业号；不解除任何已有受限状态。故障测试后续只手动启动，避免普通提交自动重试。

## 固定证据与剩余范围

CI artifact16997360633，12430118B，ZIP SHA256 `6f1e3c77167df5c015672c411585e39260bdf502ddd2849ea6ad545bf3499c39`。含两个独立用例、真实上传文件、模板、许可、MP4、逐帧证据和截图；首错与完整数值另见 `B-MULTIFILE-AND-SOURCE-RECEIPT.json`。独立私有Library备份/回取结果见同交接的备份索引，不把仅上传登记当逐字节验证。

上海三项本轮不再预检：只列 `B-SHANGHAI-MINIMAL-CUSTODY-ENTRIES.md` 原B-01取源状态保管路径、原B-03受控模型绑定保管入口、原B-04本项目多图视觉绑定/旧请求保管入口。不询问账号密钥、不接供应商、不付费；真人/照片生成、真实视觉AI、抖音同作品获准源仍未验。

后续最终提交仅追加本轮已知拒绝记录及简短提示，UI操作/渲染路径仍是上述固定实测版；不重跑已通过媒体。本轮所有CI和本地命令均结束。
