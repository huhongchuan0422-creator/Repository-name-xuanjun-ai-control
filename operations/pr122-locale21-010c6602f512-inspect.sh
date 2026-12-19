#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,subprocess,stat,tempfile,time,shutil,zipfile,concurrent.futures as cf,http.client
from pathlib import Path
pin='010c6602f512b37552000b6ebf47398aa149c3b057702bde1593dde70e9fe61d'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
area=b/'public-deltas'/job
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
import sys,traceback
def hook(t,v,tb):sys.exit(50+traceback.extract_tb(tb)[0].lineno)
sys.excepthook=hook
before=(p/'before').read_bytes();after=(p/'after2').read_bytes()
assert sha(before)=='70ca0baaeccd807ba6e576e001c4928df5064959272e1b365324d8a26780298e'
assert sha(after)==(p/'ok').read_text() and conf.read_bytes()==before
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
events={}
import ssl
tls=ssl.create_default_context()
def get(path):
    import socket
    c=http.client.HTTPSConnection('xuanjunai.xin',timeout=4,context=tls)
    c._create_connection=lambda *a,**k:socket.create_connection(('127.0.0.1',443),timeout=4)
    try:
        c.request('GET',path,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Website-Check'})
        res=c.getresponse();buf=res.read(5000001)
        return res,buf
    finally:c.close()
preserved=['/downloads/','/fr/downloads/','/global-orbit/','/customer/center/','/zh-cn/marketplace/','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/']
def checkkeep(path):
    r,v=get(path)
    assert r.status==200 and len(v)>100
    return sha(v)
with cf.ThreadPoolExecutor(4) as pool:original=list(pool.map(checkkeep,preserved))
assert get('/customer/center/api/me')[0].status==403
sample=list(rules['routes'])
assert all(k in rules['routes'] for k in sample)
assert (b/'current').resolve()==live

f=Path('/tmp/'+job+'-active.jsonl')
if f.exists():sys.exit({'reload':21,'check':22,'preserve':23,'me':24,'private':25}.get(json.loads(f.read_bytes())['status'].get('step'),26))
PY
