#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import os,subprocess,pwd,sqlite3
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
p=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))/'nc3.db'
st=os.statvfs(p.parent)
if st.f_bavail*st.f_frsize<20000000:raise SystemExit(81)
user=subprocess.check_output(['systemctl','show','nhww.service','-p','User','--value'],text=True).strip() or 'root'
uid=pwd.getpwnam(user).pw_uid
for i,f in enumerate([p.parent,p,Path(str(p)+'-wal'),Path(str(p)+'-shm')]):
 if f.exists() and f.stat().st_uid!=uid:raise SystemExit(82+i)
try:
 with sqlite3.connect(p.as_uri()+'?mode=ro',uri=True) as d:
  if d.execute('PRAGMA quick_check').fetchone()!=('ok',):raise SystemExit(86)
except sqlite3.Error:raise SystemExit(87)
raise SystemExit(88)
PY
