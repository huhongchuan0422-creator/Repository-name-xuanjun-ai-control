# B 可点击交付短清单

实测代码 `cf1d8d3c6a4f8a5adea28ed6dac77d2d445d08d3`；[作业49792314600 / 153402774864](https://github.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/actions/runs/49792314600/job/153402774864)。原B同宿主HTTP页面真实点击，无新发布页/常驻对外地址。

| 字段 | 实际UI操作 | 本轮结果 |
|---|---|---|
| source/work/license | 原文 `#source-share`；链接、本地参考片、Commons搜索三入口 | 原作品与许可保留；受限原件不重试。 |
| timeline/cuts | `#new-cut-seconds` → `#add-cut` → `#save` | 明确手动编排34秒分槽，原0检测点不改。 |
| uploaded files/material IDs | `#replacement-files` 多选 → `#upload-materials` | 两份实际不同自有文件入库。 |
| materialsBySlot | `#material-1` / `#material-2` → 保存 | 文件和选择重启读回；点播真实所选文件。 |
| output/url/SHA | `#render` → `#download` → `#play` | 68.88秒/1722帧、video+audio、同SHA、1×完整ended。 |
| denied source state | `#entry-status` / 受限搜索项 | 新Felix处理端HEAD403即停；模板保留，提示用户明确选有权本机素材，无自动换源。 |

可复用输入：`B-owned-local-materials-package.zip`（两份80秒自有几何素材；无用户照片、无参照片）。本轮输出是按Clip presentazione保留模板的新素材合成，不是原片重剪；参照署名Vic-linux/CC BY-SA3.0与实际素材、AAC基线音轨分别记录。

输出SHA256：`bfa87b2a35492ce4ea26a4761a4384036e322bc8523e9be8ae0865964de7ca08`。

本地合成单项PASS；不同作品搜索/读416帧/模板已到，但处理端403停止，整次CI为FAIL。三件已知受限来源状态均保留。详细SHA、像素核源和失败点见 `B-MULTIFILE-UI-DELIVERY.md` / `B-MULTIFILE-AND-SOURCE-RECEIPT.json`；独立备份回取见 `B-MULTIFILE-BACKUP-INDEX.json`。

上海原保管入口仅见 `B-SHANGHAI-MINIMAL-CUSTODY-ENTRIES.md`，本轮不重预检、不问密钥、不发模型请求。A/现网/权限/费用不动。
