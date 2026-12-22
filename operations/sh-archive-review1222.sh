#!/usr/bin/bash
set -eu
d=$(mktemp -d /run/xjcare.XXXXXXXX)
cat > "$d/job" <<'PY'
import time,os,stat,subprocess as sp,hashlib,json,shutil,glob
from pathlib import Path as P
def digest(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(524288),b''):h.update(b)
 return h.hexdigest()
def check(p,source=True):
 assert p.resolve()==p and p.is_dir()
 result={}
 for d,dirs,files in os.walk(p,onerror=lambda e:(_ for _ in ()).throw(e)):
  for x in [P(d)]+[P(d)/n for n in files]:
   s=x.lstat()
   assert not x.is_symlink() and (x.is_dir() or x.is_file()) and not os.path.ismount(x)
   if source:
    assert not s.st_uid and not s.st_mode&0o022 and s.st_mtime<time.time()-86400*2
   result[str(x.relative_to(p))]=(s.st_uid,s.st_gid,s.st_mode,int(s.st_mtime),{k:os.getxattr(x,k).hex() for k in os.listxattr(x)},digest(x) if x.is_file() else '')
  assert all(not (P(d)/n).is_symlink() for n in dirs)
 return result
def idle(p):
 prefix=str(p)+'/'
 for f in glob.glob('/proc/[0-9]*/fd/*')+glob.glob('/proc/[0-9]*/cwd')+glob.glob('/proc/[0-9]*/exe'):
  try:t=os.readlink(f)
  except OSError:continue
  assert not (t==str(p) or t.startswith(prefix))
 for f in glob.glob('/proc/[0-9]*/maps'):
  try:txt=P(f).read_text(errors='ignore')
  except OSError:continue
  assert prefix not in txt
paths=[P(p) for p in ['/root/official-site-alias-review-kja2v3kd','/root/official-site-brand-review-77kyff_b','/root/official-site-domain-review-xejqjhb6','/root/official-site-market-review-ppukwzvn','/var/lib/xj-cloud-release-intake/pr122-first-five-x7bigg0u','/var/lib/xj-cloud-release-intake/pr122-geo-robots-d8a28b1a','/var/lib/xj-cloud-release-intake/pr122-orbit21-e0ea8925-r2-p9hh07_m']]
dest=P('/var/backups/xj-cold-sh-review-1222')
dest.mkdir(mode=0o700,parents=True)
selected={}
for p in paths:
 try:
  idle(p)
  selected[p]=check(p)
  print('verified source',p,len(selected[p]))
 except (OSError,AssertionError):print('skip',p)
assert selected and len({x.name for x in selected})==len(selected)
img=dest/'copies.sqfs'
assert shutil.disk_usage('/').free>900000000
sp.run(['mksquashfs',*selected,img,'-keep-as-directory','-noappend','-processors','1','-no-progress','-quiet','-no-exports'],check=True)
m=dest/'test'
m.mkdir()
sp.run(['mount','-t','squashfs','-o','loop,ro,nosuid,nodev,noexec',img,m],check=True)
try:
 for p,items in selected.items():
  copy=check(m/p.name,False)
  assert copy==items,(p,len(copy),len(items))
finally:sp.run(['umount',m],check=True)
(dest/'restore.json').write_text(json.dumps(dict(sha256=digest(img),paths=[str(p) for p in selected],restore='unsquashfs -d EMPTY_DIRECTORY copies.sqfs then restore each directory at original absolute path')))
os.sync()
for p,items in selected.items():
 idle(p)
 assert items==check(p)
 assert shutil.rmtree.avoids_symlink_attacks
 shutil.rmtree(p)
 print('archived',p)
print('bytes',img.stat().st_size)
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