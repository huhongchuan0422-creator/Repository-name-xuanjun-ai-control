#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,re,subprocess,stat,tempfile,time,signal,fcntl
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
assert (b/'current').resolve()==live
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert conf.resolve()==conf and conf.is_file()
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
job='pr122-orbit-overview-v1'
p=Path('/var/lib/xj-cloud-release-intake')/job
area=b/'public-deltas'/job
dest=area/'overview.json'
target='/api/public/task-center/overview/v1'
assert p.resolve()==p and dest.resolve()==dest
def check(path):
 r=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','--max-time','8','-w','%{http_code}','https://xuanjunai.xin'+path])
 return int(r[-3:]),r[:-3]
def live_assets():
 for url,h in [('/global-orbit/','e0ea8925011124b9992a92363a4d46a0e0cf34180fdf19adcb9eaa258918202e'),('/global-orbit/orbit-e799.js','96628db35829a5ab70febe2746cada22ed1a702ed754359f4a79a9a9ceaeaf7f')]:
  status,data=check(url)
  assert status==200 and sha(data)==h
live_assets()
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
def verify():
 import json
 assert conf.read_bytes()==after
 code,body=check(target)
 assert code==503 and json.loads(body)==dict(error='snapshot_unready')
 live_assets()
assert conf.read_bytes()==before and check(target)[0]==404 and not os.path.lexists(dest)
try:
 set_conf(before,after)
 subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
 reload()
 verify()
except Exception:
 if conf.read_bytes()==after:
  set_conf(after,before)
  reload()
  assert check(target)[0]==404
 raise
PY
