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
assert not any(not (p.is_symlink() or p.is_dir() or p.is_file()) or p.lstat().st_mtime>time.time()-86400*4 for p in a.rglob('*'))
for p in P('/proc').glob('[0-9]*'):
 if p.stat().st_uid!=user.pw_uid:continue
 try:
  assert b'_update' not in (p/'cmdline').read_bytes()
  for f in [p/'cwd',p/'exe',*(p/'fd').glob('*')]:
   try:assert '_update' not in os.readlink(f)
   except OSError:pass
 except OSError:pass
assert (r/'externals.2.338.0').is_dir() and (r/'bin.2.338.0').is_dir() and (r/'bin.2.338.2').is_dir()
assert (r/'update.finished').exists()
import resource
resource.setrlimit(resource.RLIMIT_FSIZE,(320000000,320000000))
out=r/'_work/xj-update-externals-1222.tar.gz'
assert not out.exists() and not out.is_symlink()
with out.open('xb') as f:
 subprocess.run(['tar','--xattrs','--acls','-czf','-','externals'],cwd=a.parent,stdout=f,check=True)
 os.fsync(f.fileno())
subprocess.run(['tar','--xattrs','--acls','-dzf',out],cwd=a.parent,check=True)
assert a.resolve()==a and b==(r/'externals').resolve() and shutil.rmtree.avoids_symlink_attacks
assert not any(p.lstat().st_mtime>time.time()-86400*4 for p in a.rglob('*'))
shutil.rmtree(a)
print('archived inactive runner cache',out.stat().st_size)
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