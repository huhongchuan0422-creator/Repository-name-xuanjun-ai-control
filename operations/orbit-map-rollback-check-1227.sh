#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,os,json,subprocess,base64,zlib,hashlib
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
p=Path('/var/lib/xj-cloud-release-intake/pr122-orbit-points-887895d5')
p.mkdir(mode=0o700,exist_ok=True)
assert p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&0o077
import re,sys,traceback
sys.excepthook=lambda *a:sys.exit(100+traceback.extract_tb(a[2])[-1].lineno)
c=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert c.resolve()==c and c.stat().st_uid==0 and not c.stat().st_mode&0o022
import signal,tempfile,time,stat
conf=c
sha=lambda b:hashlib.sha256(b).hexdigest()
target='/api/public/task-center/points/v1'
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
assert check(target)[0]==404
assert sha(check(url)[1])=='c463d42ab623b1dafb174549d39ff8f55ed3c0dd710cd19510f85f514e446854'
assert not os.path.lexists('/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-points-887895d5/points.json')
v=0
line=next(x for x in after.decode().splitlines() if 'location = /global-orbit/orbit-e799.js ' in x)
new=Path('/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-points-887895d5/global-orbit/orbit-e799.js')
v+=int('try_files /global-orbit/orbit-e799.js ' in line)
v+=int('try_files $uri' in line)*2
v+=int('open_file_cache' in subprocess.check_output(['/usr/sbin/nginx','-T'],stderr=subprocess.DEVNULL,text=True))*4
v+=int(new.stat().st_mode&4>0)*8
v+=int(all(d.stat().st_mode&1 for d in new.parents))*16
v+=int('root '+str(new.parent.parent)+';' in line)*32
v+=int(sha(new.read_bytes())=='887895d5b39cb70e454c9eabd92f97721407f8d0a4d4951e488fbe2efb99e644')*64
raise SystemExit(70+v)
PY