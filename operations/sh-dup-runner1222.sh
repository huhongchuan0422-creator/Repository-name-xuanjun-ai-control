#!/usr/bin/bash
set -eu
d=$(mktemp -d /run/xjcare.XXXXXXXX)
cat > "$d/job" <<'PY'
import os,sys,pwd,time,shutil,stat,subprocess
from pathlib import Path as P
user=pwd.getpwnam('githubrunner')
os.setgroups([])
os.setgid(user.pw_gid)
os.setuid(user.pw_uid)
r=P('/home/githubrunner/actions-runner')
a=r/'_work/_update/externals'
b=(r/'externals').resolve()
assert a.resolve()==a and b.parent==r and b.name=='externals.2.338.2'
assert a.stat().st_mtime<time.time()-7*86400
assert not any(p.is_symlink() or not (p.is_dir() or p.is_file()) or p.stat().st_mtime>time.time()-86400*6 for p in a.rglob('*'))
for p in P('/proc').glob('[0-9]*'):
 if p.stat().st_uid!=user.pw_uid:continue
 try:
  assert b'_update' not in (p/'cmdline').read_bytes()
  for f in [p/'cwd',p/'exe',*(p/'fd').glob('*')]:
   try:assert '_update' not in os.readlink(f)
   except OSError:pass
 except OSError:pass
subprocess.run(['diff','-qr',a,b],stdout=subprocess.DEVNULL,check=True)
assert a.resolve()==a and b==(r/'externals').resolve() and shutil.rmtree.avoids_symlink_attacks
shutil.rmtree(a)
print('cleared verified duplicate update cache')
PY
cat > "$d/start" <<'EOF'
cd "$(dirname "$0")"
umask 077
python3 -I -u job >out 2>&1
echo "exit $? avail $(df -B1 --output=avail / |tail -1)" >>out
install -m 600 -o xj-shanghai-publish out /run/xj-disk-sizes-1222
rm -f job out start
rmdir "$PWD"
EOF
systemd-run --quiet --collect -p RuntimeMaxSec=1800 -p Nice=12 -p PrivateMounts=yes /usr/bin/bash "$d/start"