#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,subprocess,time,sqlite3
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))
device=p.stat().st_dev
def free():
 st=os.statvfs(p)
 return st.f_bavail*st.f_frsize
def command(args):
 return subprocess.run(args,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=60)
for path in ['/var/log/journal','/run/log/journal']:
 j=Path(path)
 if j.is_dir() and j.stat().st_dev==device and free()<256*1024*1024:
  command(['journalctl','--rotate'])
  command(['journalctl','--directory',str(j),'--vacuum-size=256M'])
if free()<256*1024*1024:
 for folder in ['/root/.cache/pip','/root/.npm/_cacache','/home/admin/.cache/pip','/home/admin/.npm/_cacache']:
  root=Path(folder)
  if root.is_symlink() or not root.is_dir() or root.stat().st_dev!=device:continue
  for directory,dirs,files in os.walk(root,followlinks=False):
   for name in files:
    f=Path(directory)/name
    if not f.is_symlink() and f.is_file() and f.stat().st_dev==device:f.unlink()
   if free()>=256*1024*1024:break
  if free()>=256*1024*1024:break
if free()<32*1024*1024:raise SystemExit(93)
command(['systemctl','reset-failed','nhww.service'])
if command(['systemctl','restart','nhww.service']).returncode:raise SystemExit(94)
for _ in range(10):
 if command(['curl','-fsS','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin/nhww/api/health']).returncode==0:break
 time.sleep(1)
else:raise SystemExit(95)
with sqlite3.connect((p/'nc3.db').as_uri()+'?mode=ro',uri=True,timeout=5) as db:
 if db.execute('PRAGMA quick_check').fetchone()!=('ok',):raise SystemExit(96)
print('NHWW_HEALTH_AND_SQLITE_OK')
PY
