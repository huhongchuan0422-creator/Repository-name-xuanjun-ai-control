#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,subprocess
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))
s=os.statvfs(p)
kind=subprocess.check_output(['findmnt','-n','-o','FSTYPE','--target',str(p)],text=True).strip()
if s.f_favail==0:raise SystemExit(121)
if s.f_bfree*s.f_frsize>=512*1024*1024 and kind=='ext4':raise SystemExit(122)
if s.f_bfree*s.f_frsize>=512*1024*1024:raise SystemExit(123)
if s.f_bfree*s.f_frsize<32*1024*1024:raise SystemExit(124)
raise SystemExit(125)
PY
