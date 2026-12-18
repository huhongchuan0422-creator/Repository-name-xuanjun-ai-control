#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,re,time,subprocess
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))
dev=p.stat().st_dev
now=time.time()
def free():
 s=os.statvfs(p)
 return s.f_bavail*s.f_frsize
for d in (Path('/var/log'),Path('/var/log/nginx')):
 if d.is_symlink() or not d.is_dir():continue
 for f in sorted(d.glob('*.gz'),key=lambda x:x.lstat().st_mtime):
  if free()>=256*1024*1024:break
  if not f.is_symlink() and f.is_file() and f.stat().st_dev==dev and f.stat().st_mtime<now-14*86400:
   f.unlink()
for d in Path('/var/tmp').iterdir():
 if free()>=256*1024*1024:break
 if d.is_symlink() or not d.is_dir() or not re.fullmatch(r'nhww-(?:six|fourth-workflow|fifth-workflow)-[a-f0-9]{16}',d.name):continue
 if d.stat().st_dev!=dev or d.stat().st_mtime>=now-86400:continue
 for f in d.iterdir():
  if not f.is_symlink() and f.is_file() and (f.name=='payload' or f.name.isdigit()):f.unlink()
if free()<32*1024*1024:raise SystemExit(112)
subprocess.run(['systemctl','reset-failed','nhww.service'],check=True,timeout=15)
subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=35)
for _ in range(10):
 r=subprocess.run(['curl','-fsS','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin/nhww/api/health'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 if not r.returncode:break
 time.sleep(1)
else:raise SystemExit(113)
print('NHWW_HEALTH_OK')
PY
