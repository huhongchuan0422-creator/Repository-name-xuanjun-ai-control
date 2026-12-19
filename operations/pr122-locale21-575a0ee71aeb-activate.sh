#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,http.client,json,os,re,socket,stat,subprocess,tempfile,time,zipfile
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
pin='575a0ee71aebac2b7ab08efdca45bba02bd7c088691b771ef0a0ce331bda4223'
job='pr122-locale21-'+pin[:12]
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=conf.read_bytes()
prefix='/customer/workspace/geo/'
ng='/usr/sbin/nginx'
data={}

events=data
area=Path('/var/lib/xuanjun-geo-static')/pin
p=Path('/var/lib/xj-cloud-release-intake')/job
def note(state):
    fd=os.open('/tmp/'+job+'-active.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
    os.fchmod(fd,0o644)
    with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state=state,current=sha(conf.read_bytes()),status=events))+'\n')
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

def state():
 return [(r.status,sha(b)) for r,b in map(get,['/','/customer/center/','/marketplace/','/global-orbit/','/delivery/previews/geo-growth/v7-e3a91b74/'])]
def anonymous():
 r,b=get('/customer/center/api/me')
 assert r.status in (401,403) and 'application/json' in r.getheader('Content-Type','')
stage='base'
after=None
try:
 assert sha(before)==Path('/var/lib/xj-cloud-release-intake/pr122-locale21-e45e68bcf894/ok').read_text()
 assert p.resolve()==p and area.resolve()==area and not area.exists()
 assert not p.exists()
 src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
 assert src.resolve()==src and sha(src.read_bytes())==pin
 z=zipfile.ZipFile(src)
 manifest=z.namelist()
 assert len(set(manifest))==len(manifest)==10
 stage='stage'
 p.mkdir(mode=0o700)
 if not area.parent.exists():area.parent.mkdir();area.parent.chmod(0o755)
 assert area.parent.stat().st_uid==0 and not area.parent.stat().st_mode&0o022
 area.mkdir()
 for k in manifest:
  assert k.startswith(prefix[1:]) and '..' not in k and re.fullmatch('[a-z0-9./-]+',k)
  f=area/k
  f.parent.mkdir(parents=True,exist_ok=True)
  f.write_bytes(z.read(k));f.chmod(0o444)
  assert f.read_bytes()==z.read(k)
 for f in area.rglob('*'):
  if f.is_dir():f.chmod(0o555)
 area.chmod(0o555)
 if True:
  head="""add_header Cache-Control "private, no-store, max-age=0" always;
 add_header X-Robots-Tag "noindex, nofollow, noarchive" always;
 add_header X-Content-Type-Options nosniff always;
 add_header Referrer-Policy same-origin always;
 add_header Content-Security-Policy "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'" always;
 autoindex off; etag off; if_modified_since off; """
  urls={'/'+k:k for k in manifest}
  urls[prefix]=prefix[1:]+'index.html'
  def make(folder):
   lines=['location = '+u+' { '+head+'limit_except GET { deny all; } root '+str(folder)+'; try_files /'+k+' =404; }' for u,k in sorted(urls.items())]
   return '\n'.join(lines+['location '+s+' { '+head+'return 404; }' for s in ['= '+prefix[:-1],'^~ '+prefix]])+'\n'
  block=make(Path('/var/lib/xuanjun-geo-static')/pin)
  data['rule']=sha(block.encode())
  assert sha(before)==Path('/var/lib/xj-cloud-release-intake/pr122-locale21-e45e68bcf894/ok').read_text()
  prior=block.replace(pin,'0f0cdd50f4b612a76f26494c1494f18637b01ee57f96c0740933f5c40fbbf9f9')
  assert sha(prior.encode())=='41cd3b01e192aa4db701d20b65d984295911c044cf45ae968bdaf251d539f7c8'
  assert before.count(prior.encode())==1
  candidate=before.replace(prior.encode(),block.encode(),1)
  assert candidate.replace(block.encode(),prior.encode(),1)==before
 after=candidate
 assert sha(after)=='9de985b7647103296ad79653e862381d6cec974b9cd69e68dd4eccc57827e2ee'
 assert after.replace(block.encode(),prior.encode(),1)==before and after.count(block.encode())==1
 (p/'before').write_bytes(before);(p/'candidate').write_bytes(after)
 stage='baseline'
 assert get(prefix)[1]==(area.parent/'0f0cdd50f4b612a76f26494c1494f18637b01ee57f96c0740933f5c40fbbf9f9'/prefix[1:]/'index.html').read_bytes()
 original=state()
 assert all(x[0]==200 for x in original)
 anonymous()
 assert Path('/proc/%d/cmdline'%pid).read_bytes().startswith(b'nginx: master')
 stage='loading'
 set_conf(before,after)
 reload()
 limit=time.monotonic()+75
 while get(prefix)[1]!=z.read(prefix[1:]+'index.html'):
  if time.monotonic()>limit:raise TimeoutError
  time.sleep(1)
 stage='assets'
 for u,k in urls.items():
  r,b=get(u+'?project=check')
  assert r.status==200 and b==z.read(k)
  assert 'no-store' in r.getheader('Cache-Control','') and 'noindex' in r.getheader('X-Robots-Tag','')
  assert "script-src 'self';" in r.getheader('Content-Security-Policy','')
 assert get(prefix+'src/')[0].status==404 and get(prefix+'geo-site-public-search.json')[0].status==404
 stage='preserved'
 assert original==state()
 anonymous()
 assert conf.read_bytes()==after
 events['verified']=len(urls)
 (p/'verified').write_text(sha(after))
 note('verified')
except BaseException as e:
 import traceback
 events['error']=[stage,type(e).__name__,traceback.extract_tb(e.__traceback__)[-1].lineno]
 if after is not None and conf.read_bytes()==after:
  set_conf(after,before);reload()
  assert get(prefix)[1]==(area.parent/'0f0cdd50f4b612a76f26494c1494f18637b01ee57f96c0740933f5c40fbbf9f9'/prefix[1:]/'index.html').read_bytes()
  note('rolled_back')
 else:note('unchanged')
 raise
PY
