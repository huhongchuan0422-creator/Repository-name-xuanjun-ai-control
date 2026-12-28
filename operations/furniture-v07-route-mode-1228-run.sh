#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,os,json,subprocess,base64,zlib,hashlib
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
p=Path('/var/lib/xj-cloud-release-intake/pr122-furniture-v07-1228')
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
base=Path('/var/www/wenwenwenyiyiyi.work')
assert (base/'current').resolve().name=='pr122-orbit21-e0ea8925-r2'
before=c.read_bytes()
assert c.read_bytes()==(p/'before').read_bytes()
for site in ('cn','global'):
 assert check('/home-living/'+site+'/')[0]==404
 root=base/'public-deltas'/('furniture-v07-'+site)
 for n,q in enumerate([root,root/'home-living',root/'home-living'/site,root/'home-living'/site/'index.html']):
  if not q.stat().st_mode&4 or (q.is_dir() and not q.stat().st_mode&1):raise SystemExit(40+n)
raise SystemExit(48)
PY
