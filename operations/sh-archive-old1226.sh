#!/bin/bash
set -eu
r=/home/githubrunner/actions-runner
test "$(readlink -f "$r/externals")" = "$r/externals.2.338.2"
test "$(readlink -f "$r/bin")" = "$r/bin.2.338.2"
test -f "$r/update.finished"
d=$(mktemp -d /run/xjarchive.XXXXXXXX)
cat >"$d/job" <<'PY'
import os, time, subprocess as sp, glob, stat, shutil, resource, hashlib, json
from pathlib import Path as P
os.umask(0o077)
def idle(p):
  s=str(p)
  for n in glob.glob('/proc/[0-9]*/fd/*')+glob.glob('/proc/[0-9]*/cwd')+glob.glob('/proc/[0-9]*/exe'):
    try: dst=os.readlink(n)
    except OSError: continue
    assert not (dst==s or dst.startswith(s+'/'))
  for n in glob.glob('/proc/[0-9]*/cmdline')+glob.glob('/proc/[0-9]*/maps'):
    try: v=P(n).read_bytes()
    except OSError: continue
    assert os.fsencode(s) not in v
def snap(p):
  assert p.resolve()==p and p.is_dir()
  out={}
  for d,dirs,files in os.walk(p,followlinks=False):
    for q in [P(d)]+[P(d)/x for x in dirs+files]:
      s=q.lstat()
      assert s.st_dev==p.stat().st_dev and not os.path.ismount(q)
      assert s.st_mtime < time.time()-86400*7
      assert stat.S_ISREG(s.st_mode) or stat.S_ISDIR(s.st_mode) or stat.S_ISLNK(s.st_mode)
      out[str(q)]=(s.st_ino,s.st_ctime_ns,s.st_mode,s.st_size)
  return out
dest=P('/var/backups/xj-cold-1226')
dest.mkdir(mode=0o700,exist_ok=True)
for p in map(P,["/home/githubrunner/actions-runner/externals.2.338.0","/home/githubrunner/actions-runner/bin.2.338.0","/var/tmp/huaduo-runtime22-k_xrs5f2","/var/tmp/huaduo-v4-resume-8wsx2zv2"]):
  a=dest/(p.name+'.tar.gz')
  if a.exists() or shutil.disk_usage('/').free<3200000000:continue
  try:
    assert all(sp.run(['grep','-rFqs',str(p),d]).returncode==1 for d in ['/etc/systemd/system','/etc/nginx'] if P(d).exists())
    idle(p)
    v=snap(p)
    def cap():resource.setrlimit(resource.RLIMIT_FSIZE,(500000000,500000000))
    with a.open('xb') as f:
      sp.run(['tar','--no-recursion','--acls','--xattrs','--selinux','-czf','-','--null','-T','-'],cwd=p.parent,input=b''.join(os.fsencode(str(P(x).relative_to(p.parent)))+b'\0' for x in sorted(v)),stdout=f,check=True,preexec_fn=cap)
      os.fsync(f.fileno())
    sp.run(['tar','--acls','--xattrs','--selinux','-dzf',a],cwd=p.parent,check=True)
    idle(p)
    assert v==snap(p) and shutil.rmtree.avoids_symlink_attacks
  except (OSError,AssertionError,sp.CalledProcessError) as e:
    print('skip', p, type(e).__name__)
    if a.is_file():a.unlink()
    continue
  with a.open('rb') as f:h=hashlib.sha256(); [h.update(b) for b in iter(lambda:f.read(1048576),b'')]
  a.with_suffix('.json').write_text(json.dumps({'original':str(p),'archive_sha256':h.hexdigest()}))
  os.sync()
  shutil.rmtree(p)
  print('archived',p)
PY
cat >"$d/start" <<'EOF'
cd "$(dirname "$0")"
python3 -I job >out 2>&1
df -B1 / >>out
install -m 600 -o xj-shanghai-publish out /run/xj-disk-sizes-1222
rm -f job start out
rmdir "$PWD"
EOF
systemd-run --quiet --collect -p Nice=12 -p RuntimeMaxSec=420 /bin/bash "$d/start"