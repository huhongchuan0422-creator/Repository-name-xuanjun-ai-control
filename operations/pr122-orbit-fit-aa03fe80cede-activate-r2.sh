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
job='pr122-orbit-fit-aa03fe80cede'
p=Path('/var/lib/xj-cloud-release-intake')/job
area=b/'public-deltas'/job
key='global-orbit/orbit-e799.css'
src=live/'public'/key
dest=area/key
assert src.resolve()==src and sha(src.read_bytes())=='72767defef536d2872b3fd879f12dfb38295d2eeaa4fe7ecdd276f1be1726803'
pin='aa03fe80cede8123cbfc77abb26cd5d01b1f78ce37edbdc0c235f1ba1d9f8a8c'
assert p.resolve()==p and dest.resolve()==dest

before=(p/'before').read_bytes()
after=(p/'after').read_bytes()
assert sha(after)==(p/'ok').read_text() and sha(dest.read_bytes())==pin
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
stage=20
def fail(t,v,tb):
 while tb.tb_next:tb=tb.tb_next
 os._exit(stage if stage!=20 else min(199,100+tb.tb_lineno))
import sys
sys.excepthook=fail
def check(expected):
 global stage
 for url,h in [('global-orbit/orbit-e799.css',expected),('global-orbit/', 'e0ea8925011124b9992a92363a4d46a0e0cf34180fdf19adcb9eaa258918202e'),('global-orbit/orbit-e799.js','96628db35829a5ab70febe2746cada22ed1a702ed754359f4a79a9a9ceaeaf7f')]:
  stage=(30 if expected==pin else 40)+['global-orbit/orbit-e799.css','global-orbit/','global-orbit/orbit-e799.js'].index(url)
  for trial in range(5):
   r=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','8','https://xuanjunai.xin/'+url])
   if sha(r)==h:break
   time.sleep(1)
  else:raise ValueError('DIGEST')

assert conf.read_bytes()==before
check(sha(src.read_bytes()))
try:
 stage=51
 set_conf(before,after)
 stage=52
 subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
 stage=53
 reload()
 check(pin)
except Exception:
 previous=stage
 if conf.read_bytes()==after:
  set_conf(after,before)
  reload()
  check(sha(src.read_bytes()))
 stage=previous
 raise
PY
