#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,subprocess,stat,tempfile,time,shutil,zipfile,concurrent.futures as cf,http.client
from pathlib import Path
pin='3ce01eba9ee167c9d0a98e6f13a525c63f9235569c61c10a7c67e155f154b438'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
area=b/'public-deltas'/job
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=(p/'before').read_bytes();after=(p/'after2').read_bytes()
import sys
if conf.read_bytes()!=before:sys.exit(41 if conf.read_bytes()==after else 42)
if shutil.disk_usage(b).free<128*1024**2:sys.exit(43)
assert sha(before)=='6a92b29604f39924eb70e3b46d65e9139bba9b66c545f21ddd9f085091cd9dbe'
assert sha(after)==(p/'ok').read_text()=='0495e8bf326715c0bc91fb67ea1033e33c3fd6b1c1c461bca589b6a718d224bd' and conf.read_bytes()==before
assert (b/'current').resolve()==live and shutil.disk_usage(b).free>128*1024**2
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert src.resolve()==src and sha(src.read_bytes())==pin
rows=json.loads(zipfile.ZipFile(src).read('delta.json'))['files']
for r in rows:
    k=r['path'];f=live/'public'/k if r['source'] in ('main','new') else b/'public-deltas'/r['source']/k;g=area/k
    assert g.resolve()==g and g.stat().st_uid==0 and not g.stat().st_mode&0o022
    assert (sha(f.read_bytes()) if f.is_file() else None)==r['before']
    assert sha(g.read_bytes())==r['sha256']
rules=json.loads((p/'routes.json').read_bytes())
def get(path):
    import socket
    c=http.client.HTTPSConnection('xuanjunai.xin',timeout=4)
    c._create_connection=lambda *a,**k:socket.create_connection(('127.0.0.1',443),timeout=4)
    try:
        c.request('GET',path,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Website-Check'})
        res=c.getresponse();buf=res.read(5000001)
        return res,buf
    finally:c.close()
def check(path):
    try:
        for i in range(2):
            try:
                res,buf=get(path if not i else path+'?version='+pin[:12])
                ok=res.status==200 and buf==(area/rules['routes'][path]).read_bytes()
                if ok and path.endswith('geo-growth/'):ok='noindex' not in res.getheader('X-Robots-Tag','').lower()
                if ok and not path.endswith(('.xml','/downloads/')):ok=bool(res.getheader('Content-Security-Policy')) and res.getheader('X-Content-Type-Options')=='nosniff'
                if ok:events.pop(path,None);return True
                events[path]=[res.status,sha(buf)[:8],sha((area/rules['routes'][path]).read_bytes())[:8],bool(res.getheader('Content-Security-Policy')),res.getheader('X-Content-Type-Options')=='nosniff']
            except Exception as e:events[path]=type(e).__name__
            time.sleep(.4)
    except Exception:pass
    return False
if not sha(get('/')[1]).startswith('62020e5e'):sys.exit(44)
preserved=['/downloads/','/fr/downloads/','/global-orbit/','/customer/center/','/zh-cn/marketplace/','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/']
def checkkeep(path):
    r,v=get(path)
    assert r.status==200 and len(v)>100
    return sha(v)
with cf.ThreadPoolExecutor(4) as pool:original=list(pool.map(checkkeep,preserved))
if get('/customer/center/api/me')[0].status!=403:sys.exit(45)
sample=list(rules['routes'])
assert all(k in rules['routes'] for k in sample)
assert (b/'current').resolve()==live
PY
