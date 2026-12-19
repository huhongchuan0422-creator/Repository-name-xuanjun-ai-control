#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,os,re,json,subprocess,tempfile,socket,http.client,time
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=conf.read_bytes()
assert sha(before)=='3e764f3c8d72e77aeedc31de84443b95fd6c01f2406f66cf03dcf8fb9e8adf59'
root=b'    root $xj_locale21_root;'
api='/api/public/saas/catalog/v1'
source=Path('/var/lib/xuanjun-saas-catalog/public/catalog.json')
assert before.count(root)==1 and api.encode() not in before
rule='''    location = /api/public/saas/catalog/v1 {
        limit_except GET { deny all; }
        alias /var/lib/xuanjun-saas-catalog/public/catalog.json;
        default_type application/json;
        disable_symlinks on;
        open_file_cache off;
        etag off;
        if_modified_since off;
        include /etc/nginx/pr122-minimal-cutover/static-security.conf;
        add_header Cache-Control "no-store, max-age=0" always;
    }'''
after=before.replace(root,root+b'\n'+rule.encode(),1)
main=Path('/etc/nginx/nginx.conf').read_text()
pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pattern,main))==1
ng='/usr/sbin/nginx'

import stat,http.client,ssl
pin='ab0a75ab7983b6dd426ab06682750d415c2428d61cf8b4d9e99d093a9f1c4aea'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
assert p.resolve()==p
p.mkdir(mode=0o700,exist_ok=True)
assert not (p/'before').exists()
assert source.resolve()==source and source.is_file() and not source.stat().st_mode&2 and source.stat().st_size<=524288
raw=source.read_bytes()
assert sha(raw)==pin
snap=json.loads(raw)
assert set(snap)=={'schemaVersion','revision','generatedAt','items'} and snap['schemaVersion']==1 and type(snap['revision'])==int and snap['revision']>=0
allowed={'key','sku','provider','prices','billingMode','depends','listed','checkoutEnabled','checkoutPath','authors'}
assert type(snap['items'])==list and 0<len(snap['items'])<=500
for item in snap['items']:
 assert set(item)<=allowed and item['listed'] is True
 assert item.get('checkoutEnabled') is False and item.get('checkoutPath') is None
 assert item['prices'] is None or set(item['prices'])<={'CNY','USD','USDT'}
 assert not re.search('隔离样本|演练|测试|示例|demo|synthetic|sample-',json.dumps(item,ensure_ascii=False),re.I)
 for who in item.get('authors',[]):
  assert set(who)=={'role','name'} and who['role'] in ('creator','co_creator')
  assert '@' not in who['name'] or re.fullmatch('[^@]*[*]{3,}[^@]*@[^@]+',who['name'])
assert len(re.findall(pattern,main))==1
(p/'before').write_bytes(before)
(p/'after').write_bytes(after)
includes='\n'.join('    include '+str(p/'after' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
(p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
subprocess.run([ng,'-t','-c',str(p/'full.conf')],capture_output=True,check=True,timeout=25)
events={}
import signal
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
def request_page(path):
    import socket
    c=http.client.HTTPSConnection('xuanjunai.xin',timeout=4,context=tls)
    c._create_connection=lambda *a,**k:socket.create_connection(('127.0.0.1',443),timeout=8)
    try:
        c.request('GET',path,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Website-Check'})
        res=c.getresponse();buf=res.read(5000001)
        return res,buf
    finally:c.close()
def get(path):
    for n in range(3):
        try:
            response=request_page(path)
            if response[0].status<500 or n==2:return response
        except (TimeoutError,ConnectionError,http.client.HTTPException):
            if n==2:raise
        time.sleep(.6)

preserve=['/','/marketplace/','/customer/center/','/global-orbit/']
def check(u):
 r,v=get(u)
 assert r.status==200 and len(v)>100
 return sha(v)
orig=[check(x) for x in preserve]
assert get(api)[0].status==404 and get('/customer/center/api/me')[0].status==403
assert source.read_bytes()==raw and conf.read_bytes()==before
try:
 set_conf(before,after)
 reload()
 limit=time.monotonic()+60
 while True:
  r,v=get(api)
  if r.status==200 and v==raw:break
  if time.monotonic()>limit:raise RuntimeError('ROUTE')
  time.sleep(.8)
 assert 'no-store' in r.getheader('Cache-Control','') and r.getheader('Content-Type').startswith('application/json')
 assert [check(x) for x in preserve]==orig
 assert get('/customer/center/api/me')[0].status==403
 assert conf.read_bytes()==after
 (p/'verified').write_text(sha(after))
except BaseException:
 if conf.read_bytes()==after:set_conf(after,before);reload()
 raise
PY
