#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,re,stat,subprocess,time,sqlite3
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))
s=os.statvfs(p)
kind=subprocess.check_output(['findmnt','-n','-o','FSTYPE','--target',str(p)],text=True).strip()
device=subprocess.check_output(['findmnt','-n','-o','SOURCE','--target',str(p)],text=True).strip()
if kind!='ext4' or not device.startswith('/dev/') or not stat.S_ISBLK(os.stat(device).st_mode) or os.stat(device).st_rdev!=p.stat().st_dev:
 raise SystemExit(131)
if s.f_bavail*s.f_frsize<64*1024*1024:
 if s.f_bfree*s.f_frsize<512*1024*1024:raise SystemExit(132)
 info=subprocess.check_output(['tune2fs','-l',device],text=True,env={**os.environ,'LC_ALL':'C'})
 old=int(re.search(r'^Reserved block count:\s*(\d+)',info,re.M)[1])
 block=int(re.search(r'^Block size:\s*(\d+)',info,re.M)[1])
 new=s.f_bfree*s.f_frsize//block-(256*1024*1024//block)
 if not (256*1024*1024//block<=new<old):raise SystemExit(133)
 with open('/var/backups/nhww-ext4-reserved-blocks-restore.txt','x') as note:
  note.write(f'{device} {old} {new}\n')
 subprocess.run(['tune2fs','-r',str(new),device],check=True,timeout=20)
subprocess.run(['systemctl','reset-failed','nhww.service'],check=True,timeout=15)
subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=35)
for _ in range(10):
 r=subprocess.run(['curl','-fsS','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin/nhww/api/health'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 if not r.returncode:break
 time.sleep(1)
else:raise SystemExit(134)
with sqlite3.connect((p/'nc3.db').as_uri()+'?mode=ro',uri=True,timeout=5) as db:
 if db.execute('PRAGMA quick_check').fetchone()!=('ok',):raise SystemExit(135)
print('NHWW_HEALTH_AND_SQLITE_OK')
PY
