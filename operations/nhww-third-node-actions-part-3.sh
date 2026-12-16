#!/usr/bin/env bash
set -euo pipefail
python3 - <<'NHWW_INSTALL'
import os, tempfile
from pathlib import Path
root=Path('/var/tmp/nhww-third-node-actions-752ea301d520601c')
root.mkdir(mode=0o700,exist_ok=True)
assert not root.is_symlink() and root.stat().st_uid==0 and root.stat().st_mode & 0o077==0
with tempfile.NamedTemporaryFile(dir=root,delete=False) as handle:
    handle.write(b'WKek4LxgFQnRDO3qrcH1d3VQJ4BXMHDDDKFFctQdFvinHTHxVZ6oKui66QYK4llVkvhu7G3MZibLAuofVn8zil/Bi062gc8a4PMzFtsvhiGfjMgN1I7clgioFS7/itnTr5o6q/7CDcLTpJ29o8nopMbPL1T5p7qTK02WGuUaVOl8Lr4sVmpz5RPERBO8XXJS5OzQraALqvdRICLYzs/S8PJS0iQdSyy5Q+AW3FdSh038Z90W6BKrLpoN9REtZBVrgY9IKxSNTfWVEyryUiP6e/6G8LPUlzAS91XI8ixCZlNBf2o8Z3T31T6WYEz5IcVnJlbZ54GZgI0F9OCK/6scvnQiNFVVn0dayJtTQkcWeTEHjsvc+lLmcRmXBc5pkuiMoWmuJTV6ZT+fhy7uPWTp6NM7O/8FezTg73VrAAA=')
os.replace(handle.name,root/'3')
print('NHWW_RELEASE_PART_READY', 3)

NHWW_INSTALL
