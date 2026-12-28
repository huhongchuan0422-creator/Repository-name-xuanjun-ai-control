#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,os,json,subprocess,base64,zlib,hashlib
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
p=Path('/var/lib/xj-cloud-release-intake/pr122-furniture-v07-1228-r2')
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
orbit=check('/global-orbit/');assert orbit[0]==200
script=check(url);assert script[0]==200
anchor=b'location = /global-orbit/orbit-e799.js {'
assert before.count(anchor)==1 and b'home-living' not in before
blocks=''
assert (base/'current/public/global-orbit').is_dir()
assert not os.path.lexists(base/'current/public/home-living')

for site in ('cn','global'):
 rel='/home-living/'+site+'/'
 assert check(rel)[0]==404
 target=base/'public-deltas'/('furniture-v07-'+site)
 assert target.resolve()==target
 cfg=json.loads((Path('/etc/xj-shanghai-registered-publish')/('furniture-v07-'+site+'.json')).read_bytes())
 assert cfg['target']==str(target/'home-living')
 entry,=cfg['releases'].values()
 rows=entry['files']
 assert len(rows)==107 and all(n.startswith(site+'/') for n in rows)
 for n,item in rows.items():
  q=target/'home-living'/n
  assert q.resolve()==q and sha(q.read_bytes())==item['new']
 blocks+='location = '+rel+' { limit_except GET { deny all; } root '+str(target)+'; try_files '+rel+'index.html =404; }\n    '
 blocks+='location ^~ '+rel+' { limit_except GET { deny all; } root '+str(target)+'; index index.html; try_files $uri $uri/ =404; }\n    '
after=before.replace(anchor,blocks.encode()+anchor)
for n,b in [('before',before),('after',after)]:
 path=p/n
 if not path.exists():path.write_bytes(b)
 assert path.read_bytes()==b
try:
 set_conf(before,after)
 subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
 reload()
 for site,h in [('cn','23f1a915de607577222e30091ee134796d1e898fcd83f601c5a2429fb5df5668'),('global','5c8852cf9eec437a91845fdf6e2ce1b0e15d3d4176e6752f8188873e6b969a8a')]:
  for _ in range(12):
   status,b=check('/home-living/'+site+'/')
   if status==200 and sha(b)==h:break
   time.sleep(1)
  else:
   raise SystemExit({403:43,404:44,200:45,301:46,500:50}.get(status,51))
 assert check('/global-orbit/')==orbit and check(url)==script
 for site in ['cn','global']:
  rel='/home-living/'+site+'/'
  data=json.loads((Path('/etc/xj-shanghai-registered-publish')/('furniture-v07-'+site+'.json')).read_bytes())
  rows=next(iter(data['releases'].values()))['files']
  names=sorted(n for n in rows if n.endswith('.jpg'))
  for n in [names[0],names[-1]]:
   status,b=check('/home-living/'+n)
   assert status==200 and sha(b)==rows[n]['new']
except BaseException:
 if c.read_bytes()==after:
  set_conf(after,before);reload()
 raise
PY
