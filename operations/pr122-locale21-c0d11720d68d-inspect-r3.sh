#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import sys,traceback,shutil
def report(t,v,tb):sys.exit(40+traceback.extract_tb(tb)[0].lineno)
sys.excepthook=report
import hashlib,http.client,json,os,re,socket,stat,subprocess,tempfile,time,zipfile
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
pin='c0d11720d68d1a619bef15fa27bc2ce7428448f8457baff3e786c30f1c963fab'
job='pr122-locale21-'+pin[:12]
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=conf.read_bytes()
prefix='/customer/workspace/geo/'
ng='/usr/sbin/nginx'
data={}

events=data
area=Path('/var/lib/xuanjun-geo-static')/pin
p=Path('/var/lib/xj-cloud-release-intake')/job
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
if Path('/tmp/pr122-locale21-c0d11720d68d-active2.jsonl').is_file():
 record=json.loads(Path('/tmp/pr122-locale21-c0d11720d68d-active2.jsonl').read_bytes())
 if record['state']!='verified':sys.exit(120+record['status']['error'][-1]%100)
if shutil.disk_usage(p.parent).free<1024*1024:sys.exit(11)
if not (p/'candidate').is_file():sys.exit(12)
if (p/'candidate').read_bytes()!=before:
 if before.count(pin.encode())<10:sys.exit(13)
 if not all(t in before for t in (p/'candidate').read_bytes().splitlines() if pin.encode() in t):sys.exit(14)

assert sha((p/'before').read_bytes())=='a527ac8e51376c1ddcd9f7fbcca765d8a462d3bdbc7cfbd4b69d2af9bf135603'
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert sha(src.read_bytes())==pin
z=zipfile.ZipFile(src)
urls={'/'+k:k for k in z.namelist()}
urls[prefix]=prefix[1:]+'index.html'
assert len(urls)==11
for k in z.namelist():
 assert (area/k).read_bytes()==z.read(k)
 assert (area.parent/'0ec9d42d255477455b27cd6ae04f63971e1daf1154089112c578c0f7963b6b0c'/k).is_file()
if True:
 stage='assets'
 for u,k in urls.items():
  r,b=get(u+'?project=check')
  assert r.status==200 and b==z.read(k)
  assert 'no-store' in r.getheader('Cache-Control','') and 'noindex' in r.getheader('X-Robots-Tag','')
  assert "script-src 'self';" in r.getheader('Content-Security-Policy','')
 assert get(prefix+'src/')[0].status==404 and get(prefix+'geo-site-public-search.json')[0].status==404
anonymous()
assert all(r[0]==200 for r in state())
assert conf.read_bytes()==before
PY
