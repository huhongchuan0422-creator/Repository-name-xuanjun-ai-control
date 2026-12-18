#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,subprocess,time
base=Path('/var/log/journal')
if base.is_dir():
 subprocess.run(['journalctl','--rotate'],timeout=30,check=False)
 subprocess.run(['journalctl','--vacuum-size=96M'],timeout=30,check=False)
 for journal in base.iterdir():
  if journal.is_dir() and not journal.is_symlink():
   subprocess.run(['journalctl','--directory',str(journal),'--vacuum-size=96M'],timeout=30,check=False)
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))
st=os.statvfs(p)
if st.f_bavail*st.f_frsize<32000000:raise SystemExit(97)
subprocess.run(['systemctl','reset-failed','nhww.service'],check=True,timeout=15)
subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=35)
for _ in range(10):
 r=subprocess.run(['curl','-fsS','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin/nhww/api/health'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 if r.returncode==0:break
 time.sleep(1)
else:raise SystemExit(98)
print('NHWW_HEALTH_OK')
PY
