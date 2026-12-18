#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,subprocess
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))
dev=p.stat().st_dev
paths=['/var/lib/docker','/var/backups','/var/tmp','/tmp','/var/log','/opt','/home','/root','/var/lib','/usr']
sizes=[]
for i,name in enumerate(paths):
 d=Path(name)
 if not d.is_dir() or d.stat().st_dev!=dev:continue
 try:
  r=subprocess.run(['du','-sxB1',name],capture_output=True,text=True,timeout=7)
  sizes.append((int(r.stdout.split()[0]),i))
 except (ValueError,IndexError,subprocess.TimeoutExpired): pass
raise SystemExit(101+max(sizes,default=(0,19))[1])
PY
