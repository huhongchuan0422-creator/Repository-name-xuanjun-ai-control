# runpack3 同版源码 / 回撤 / 依赖（receipt 摘要）
- 同版源码：fault-intake-runpack3-6770a98.bundle（02aa5bce..6770a98e6c85f83dc19640e3c712349b3e48c890，verify OK）
  + 0003-…patch；payload 文件=package3/scripts/*（文件SHA256）：
  fault_intake.py 1bb9dc3dd2a715dbce504355584c55f7f5da75f3170b2c81106a276d9a2f6250 (ADD)
  task_supervisor.py b94430160906565219cba11160a5d839fbc0c77f0ef8fa249ab4e92381a03849 (live 4ede7b5bad86… 前像基础上的合并结果，alert 区逐字保留+fault 叠加；live 全字节对账=小维)
  task_supervisor_runtime.py bda07b0b662d5d59b91a874b50506f667557a922062bbb295d967336f8445d24 (从 live 精确字节 ad4805b3a548…=27af2d0 blob 零删除纯叠加)
  task_supervisor_runtime_entry.py b9af62e9122be314d2546d7bcff1bc3f37540d23cc3e4b2fd9ec956cf1bc2351（本机不装）
- release-manifest.json sha256 51f48e428fc02fc7ecb9ed447ee58ceb6da6129863aaa60e97337a8876471185
- 回撤：恢复两文件 live before-hash（ad4805b3…/4ede7b5b…，以小维装机时实测前像为准）+ 删除 fault_intake.py + 原 TC 服务一次加载；schema/DB/WAL/历史 events 不涉及；已登记 ticket/marker/refs 为 canonical 历史保留（code revert ≠ data revert）。
- 依赖：fault 链仅 Python stdlib（json/hashlib/sqlite3/time/os/re）+ 仓内 task_supervisor.canonical；无新 pip 包/服务/账号/端口；cryptography 仅为既有 bootstrap 测试线依赖，与本链无关。
