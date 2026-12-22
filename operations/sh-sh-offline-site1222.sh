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
   result[str(x.relative_to(p))]=(s.st_uid,s.st_gid,s.st_mode,s.st_mtime_ns,{k:os.getxattr(x,k).hex() for k in os.listxattr(x)},digest(x) if x.is_file() else '')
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
import fcntl
site=P('/var/www/wenwenwenyiyiyi.work')
lock=(site/'.release.lock').open('r')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
current=(site/'current').resolve()
assert current.name=='pr122-orbit21-e0ea8925-r2'
names=['pr122-website-cleanup-20261112-01','pr122-navigation-integrated-20261110','pr122-same-origin-four-20261110','pr122-dynamic-polish-20261110','pr122-dynamic-navigation-20261110','pr122-dynamic-display-nolink-20261110','pr122-dynamic-display-20261110','pr122-patent-preview-20261109-c26bcf07','pr122-shiliu-column-20261104-0de86c61']
paths=[site/'releases'/x for x in names]
assert current not in paths
for x in paths[:]:
 if any(t.resolve()==x for t in site.iterdir() if t.is_symlink()):paths.remove(x);continue
 if sp.run(['grep','-rFqs',x.name,'/etc/nginx','/etc/systemd/system']).returncode!=1:paths.remove(x)
dest=P('/var/backups/xj-cold-sh-nov-1222')
dest.mkdir(mode=0o700,parents=True)
selected={}
for p in paths:
 try:
  idle(p)
  selected[p]=check(p)
  print('verified source',p,len(selected[p]))
 except (OSError,AssertionError):print('skip',p)
assert selected and len({x.name for x in selected})==len(selected)
import zipfile,resource
img=dest/'copies.zip'
cap=min(shutil.disk_usage('/').free-1050000000,565000000)
assert cap>160000000
resource.setrlimit(resource.RLIMIT_FSIZE,(cap,cap))
manifest=json.dumps({str(p):v for p,v in selected.items()})
seen=set()
try:
 with zipfile.ZipFile(img,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=1) as z:
  z.writestr('manifest.json',manifest)
  for p,items in selected.items():
   for f,meta in items.items():
    k=meta[-1]
    if k and k not in seen:
     z.write(p/f,k)
     seen.add(k)
 with zipfile.ZipFile(img) as z:
  assert z.read('manifest.json').decode()==manifest
  for k in seen:assert hashlib.sha256(z.read(k)).hexdigest()==k
except BaseException:
 if img.exists():img.unlink()
 raise
(dest/'restore.py').write_text("""import sys,json,zipfile,os,hashlib
from pathlib import Path
target=Path(sys.argv[1])
target.mkdir(mode=0o700)
z=zipfile.ZipFile(Path(__file__).with_name('copies.zip'))
for base,items in json.loads(z.read('manifest.json')).items():
 for name,meta in items.items():
  p=target/base.lstrip('/')/name
  if meta[-1]:
   data=z.read(meta[-1])
   assert hashlib.sha256(data).hexdigest()==meta[-1]
   p.write_bytes(data)
  else:p.mkdir(parents=True,exist_ok=True)
 for name,(uid,gid,mode,mt,attrs,key) in reversed(list(items.items())):
  p=target/base.lstrip('/')/name
  os.chown(p,uid,gid)
  os.chmod(p,mode)
  for k,v in attrs.items():os.setxattr(p,k,bytes.fromhex(v))
  os.utime(p,ns=(mt,mt))
""")
(dest/'sha256').write_text(digest(img)+'  copies.zip\n')
os.sync()
print('verified',img.stat().st_size)
for p,items in selected.items():
 idle(p)
 assert check(p)==items and shutil.rmtree.avoids_symlink_attacks
 assert (site/"current").resolve()==current
 shutil.rmtree(p)
 print('archived',p)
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