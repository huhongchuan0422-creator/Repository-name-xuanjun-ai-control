#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os,json,pwd,stat,shutil
from pathlib import Path as P
files={'config':'/etc/xuanjun-desktop/config.json','registration':'/var/backups/xuanjun-desktop/current.json','switching':'/var/backups/xuanjun-desktop/switching.json','live':'/opt/xuanjun-desktop/current','state':'/var/lib/xuanjun-desktop/workspace.sqlite','service':'/etc/systemd/system/xuanjun-desktop.service','proxy':'/etc/nginx/snippets/xuanjun-desktop.conf','runtime':'/opt/xuanjun-desktop/venv/bin/python'}
o={k:os.path.lexists(f) for k,f in files.items()}
for name in ('config','registration'):
 p=P(files[name])
 if p.is_file() and p.resolve()==p and p.stat().st_size<1048576 and p.stat().st_uid==0:
  try:
   v=json.loads(p.read_bytes())
   if name=='registration':o['active']=isinstance(v.get('active'),dict)
   if name=='config':
    o['valid_fields']=set(v)=={'release','environment','tenant','principals','entitlements','providers'}
    o['has_roles']=bool(v.get('principals'))
    o['has_grants']=bool(v.get('entitlements'))
  except Exception:o[name+'_invalid']=True
for name,folder in [('config_dir','/etc/xuanjun-desktop'),('vault','/var/backups/xuanjun-desktop'),('releases','/opt/xuanjun-desktop/releases')]:
 p=P(folder)
 o[name]=p.is_dir() and p.resolve()==p and any(p.iterdir())
o['diskMiB']=shutil.disk_usage('/var').free//1048576
fd=os.open('/tmp/xj-sh-capacity-w1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(o,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY