#!/usr/bin/bash
set -eu
d=$(mktemp -d /run/xjcare.XXXXXXXX)
cat > "$d/job" <<'PY'
import os,time,subprocess as sp,stat,shutil,hashlib,pwd,resource,glob
from pathlib import Path as P
root=P('/home/admin/backup')
user=pwd.getpwnam('admin')
assert root.resolve()==root
os.chdir(root)
paths=[root/'openclaw_before_upgrade_20260918_192154',root/'openclaw_before_node24_20260918_192433']
def busy():
 refs=set()
 for f in glob.glob('/proc/[0-9]*/fd/*')+glob.glob('/proc/[0-9]*/cwd')+glob.glob('/proc/[0-9]*/exe'):
  try:refs.add(os.readlink(f))
  except OSError:pass
 for f in glob.glob('/proc/[0-9]*/maps')+glob.glob('/proc/[0-9]*/cmdline'):
  try:refs.add(P(f).read_text(errors='ignore'))
  except OSError:pass
 return '\n'.join(refs)
refs=busy()
os.setgroups([])
os.setgid(user.pw_gid)
os.setuid(user.pw_uid)
os.environ['HOME']=user.pw_dir
def snap(p):
 assert p.resolve()==p and not p.is_symlink()
 v={}
 for d,dirs,files in os.walk(p,onerror=lambda e:(_ for _ in ()).throw(e)):
  for x in [P(d)]+[P(d)/n for n in files+dirs]:
   s=x.lstat()
   assert s.st_uid==user.pw_uid and s.st_mtime<time.time()-86400*60
   assert stat.S_ISREG(s.st_mode) or stat.S_ISDIR(s.st_mode) or stat.S_ISLNK(s.st_mode)
   assert not os.path.ismount(x)
   v[str(x)]=(s.st_ino,s.st_mtime_ns,s.st_ctime_ns,s.st_blocks*512)
 return v
count=0
for p in sorted(paths,key=lambda p:p.name):
 if shutil.disk_usage('/').free>11600000000:break
 if str(p) in refs:continue
 a=p.with_name(p.name+'.xj-cold.tar.gz')
 tmp=p.with_name('.'+p.name+'.xj-part')
 if a.exists() or tmp.exists() or a.is_symlink() or tmp.is_symlink():continue
 try:
  v=snap(p)
  size=sum(t[3] for t in v.values())
  if size<20000000:continue
  cap=min(size*8//10,shutil.disk_usage('/').free-2300000000,600000000)
  if cap<10000000:break
  def limit():resource.setrlimit(resource.RLIMIT_FSIZE,(cap,cap))
  with tmp.open('xb') as out:
   sp.run(['tar','--xattrs','--acls','--numeric-owner','-czf','-','--',p.name],stdout=out,cwd=p.parent,check=True,preexec_fn=limit,stderr=sp.DEVNULL)
   os.fsync(out.fileno())
  sp.run(['tar','--xattrs','--acls','-dzf',tmp],cwd=p.parent,check=True,stdout=sp.DEVNULL,stderr=sp.DEVNULL)
  assert snap(p)==v and str(p) not in busy()
  tmp.rename(a)
  os.sync()
  assert shutil.rmtree.avoids_symlink_attacks and snap(p)==v
  shutil.rmtree(p)
  count+=1
  print('cold',size,a.stat().st_size,p.relative_to(root))
 except (OSError,AssertionError,sp.CalledProcessError):pass
 finally:
  if tmp.exists() and tmp.is_file():tmp.unlink()
print('count',count)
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