#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,subprocess,time
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))
for folder,pattern in [('/var/cache/apt/archives','*.deb'),('/var/cache/apt','*.bin')]:
 cache=Path(folder)
 if cache.is_dir() and cache.stat().st_dev==p.stat().st_dev:
  for f in cache.glob(pattern):
   if f.is_file() and not f.is_symlink(): f.unlink()
st=os.statvfs(p)
if st.f_bavail*st.f_frsize<20000000:raise SystemExit(91)
subprocess.run(['systemctl','reset-failed','nhww.service'],check=True)
subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=35)
for _ in range(10):
 r=subprocess.run(['curl','-fsS','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin/nhww/api/health'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 if r.returncode==0:break
 time.sleep(1)
else:raise SystemExit(92)
print('NHWW_RECOVERED')
PY
