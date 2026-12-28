#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,os,json,subprocess,base64,zlib,hashlib
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
p=Path('/var/lib/xj-cloud-release-intake/pr122-orbit-metrics-b825754f')
p.mkdir(mode=0o700,exist_ok=True)
assert p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&0o077
import re,sys,traceback
sys.excepthook=lambda *a:sys.exit(100+traceback.extract_tb(a[2])[-1].lineno)
c=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert c.resolve()==c and c.stat().st_uid==0 and not c.stat().st_mode&0o022
import signal,tempfile,time,stat
conf=c
sha=lambda b:hashlib.sha256(b).hexdigest()
target='/api/public/task-center/issued/v1'
url='/global-orbit/orbit-e799.js'
def check(path):
 r=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','--max-time','8','-w','%{http_code}','https://xuanjunai.xin'+path])
 return int(r[-3:]),r[:-3]

pid=int(Path('/run/nginx.pid').read_text())
def reload():
    assert pid>1 and Path('/proc/%d/exe'%pid).resolve()==Path('/usr/sbin/nginx').resolve()
    assert Path('/proc/%d/cmdline'%pid).read_bytes().startswith(b'nginx: master')
    os.kill(pid,signal.SIGHUP)
    time.sleep(1)
def set_conf(expected,new):
    info=conf.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid!=0 or conf.read_bytes()!=expected: raise RuntimeError('CONFIG_DRIFT')
    fd,tmp=tempfile.mkstemp(prefix='.pr122-download-',dir=conf.parent)
    try:
        with os.fdopen(fd,'wb') as o:
            os.fchmod(o.fileno(),stat.S_IMODE(info.st_mode));os.fchown(o.fileno(),info.st_uid,info.st_gid)
            o.write(new);o.flush();os.fsync(o.fileno())
        if conf.read_bytes()!=expected: raise RuntimeError('CONFIG_DRIFT')
        os.replace(tmp,conf)
        d=os.open(conf.parent,os.O_DIRECTORY)
        try: os.fsync(d)
        finally: os.close(d)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)
before=(p/'before').read_bytes()
after=(p/'after').read_bytes()
assert sha(after)==(p/'ok').read_text()

assert conf.read_bytes()==before
assert check(target)[0]==200
assert sha(check(url)[1])=='7693f67db15b6cc96880a06b8dfe4a4f8340bd9c85bb90bbefac7689babb9295'
assert not os.path.lexists('/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-metrics-b825754f/points.json')
try:
 set_conf(before,after)
 subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
 reload()
 assert check('/global-orbit/')[0]==200
 for i in range(15):
  status,content=check(url)
  if status==200 and sha(content)=='b825754f5cf38e1777512314a42caa78c5649fab15a66818ee462bf32e7d141a' and check(target)[0]==200:break
  if status not in (200,404,403):raise SystemExit(31)
  time.sleep(1)
 else:
  if status==404:raise SystemExit(32)
  if status==403:raise SystemExit(33)
  if sha(content)=='7693f67db15b6cc96880a06b8dfe4a4f8340bd9c85bb90bbefac7689babb9295':raise SystemExit(34)
  raise SystemExit(35)
 code,body=check(target)
 assert code==200 and json.loads(body).get('scope')=='issued-tickets' and check('/api/public/task-center/activity/v1')[0]==200 and json.loads(body)['schemaVersion']==1
 assert check('/api/public/task-center/overview/v1')[0] in (200,503)
except BaseException:
 if conf.read_bytes()==after:
  set_conf(after,before)
  reload()
  for _ in range(12):
   if check(target)[0]==200 and sha(check(url)[1])=='7693f67db15b6cc96880a06b8dfe4a4f8340bd9c85bb90bbefac7689babb9295':break
   time.sleep(1)
  else:raise SystemExit(36)
 raise
PY
