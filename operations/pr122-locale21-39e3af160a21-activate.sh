#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import os,signal,stat,time,hashlib,tempfile,subprocess,socket,ssl,http.client
from pathlib import Path
p=Path('/var/lib/xj-cloud-release-intake/pr122-locale21-39e3af160a21')
conf=Path('/etc/nginx/conf.d/pr122-apex-https.conf')
assert p.resolve()==p and p.stat().st_uid==0 and conf.resolve()==conf
sha=lambda b:hashlib.sha256(b).hexdigest()
before=(p/'before').read_bytes()
after=(p/'after').read_bytes()
assert sha(before)=='ad60a56bd0f2216f7c140d9496a4873b802d7fb1dbfb4558c239234579d0a988'
assert sha(after)==(p/'ok').read_text()
assert conf.read_bytes()==before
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


import ssl
tls=ssl.create_default_context()

old='wenwenwenyiyiyi.work'
new='xuanjunai.xin'
tls=ssl.create_default_context()
def get(host,path,method='GET'):
 c=http.client.HTTPSConnection(host,context=tls,timeout=6)
 c._create_connection=lambda *a,**k:socket.create_connection(('127.0.0.1',443),timeout=6)
 try:
  c.request(method,path);r=c.getresponse()
  return r.status,r.getheader('Location'),sha(r.read())
 finally:c.close()
def test():subprocess.run(['/usr/sbin/nginx','-t'],capture_output=True,check=True,timeout=15)
urls=['/','/about','/about/brand-platform']
baseline=[get(old,u) for u in urls]
assert [v[2][:12] for v in baseline]==['81912b83d403','91cff31462f0','0a77ffe46c0c']
def preserved():
 return [get(new,u) for u in urls+['/customer/center/','/global-orbit/']]+[get(old,u)[:2] for u in ['/robots.txt','/customer/center/','/about/']]
target=preserved()
assert all(r[0]==200 and not r[1] for r in target[:5])
assert get(new,'/customer/center/api/me')[0]==403
try:
 set_conf(before,after);test();reload()
 for i in range(15):
  if get(old,'/')[0]==301:break
  time.sleep(.6)
 for path in urls:
  for q in ['','?ref=a%2Fb&x=1']:
   for method in ['GET','HEAD']:
    assert get(old,path+q,method)[:2]==(301,'https://'+new+path+q)
    assert get(new,path+q,method)[:2]==(200,None)
 assert preserved()==target and conf.read_bytes()==after
 (p/'verified').write_text(sha(after))
except BaseException:
 if conf.read_bytes()==after:
  set_conf(after,before);test();reload()
  assert [get(old,u) for u in urls]==baseline
 raise
PY
