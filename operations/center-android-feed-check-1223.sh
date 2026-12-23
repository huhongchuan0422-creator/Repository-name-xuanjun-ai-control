#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import subprocess,sys
root=Path('/var/www/wenwenwenyiyiyi.work/current/public')
if not root.is_dir():sys.exit(21)
s=subprocess.check_output(['/usr/sbin/nginx','-T'],stderr=subprocess.DEVNULL).decode()
if str(root) not in s:sys.exit(22)
for name in ['com.xuanjun.enterprise','com.xuanjun.partner']:
 p=root/'downloads/updates/android'/name
 if p.is_symlink() or (p.exists() and any(p.iterdir())):sys.exit(23)
 for n in ('downloads','downloads/updates','downloads/updates/android'):
  if (root/n).is_symlink():sys.exit(24)
 if subprocess.check_output(['curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-o','/dev/null','-w','%{http_code}','https://xuanjunai.xin/downloads/updates/android/'+name+'/latest.json'])!=b'404':sys.exit(25)
if '/downloads/updates/' in s:sys.exit(26)
if '/downloads/' in s:sys.exit(27)
PY