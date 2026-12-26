#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import http.client,ssl,socket,hashlib,zipfile,json,threading,concurrent.futures as cf,subprocess,fcntl
from pathlib import Path
pin='31efc22a38587dc8446410043d2766c21c2a446d9b4c4d329194b2427db5895d'
job='pr122-locale21-'+pin[:12]
b=Path('/var/www/wenwenwenyiyiyi.work')
area=b/'public-deltas'/job
p=Path('/var/lib/xj-cloud-release-intake')/job
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
sha=lambda x:hashlib.sha256(x).hexdigest()
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert src.resolve()==src and sha(src.read_bytes())==pin
m=json.loads(zipfile.ZipFile(src).read('manifest.json'))
assert len(m)==1164
before=(p/'before').read_bytes()
after=(p/'after2').read_bytes()
assert before!=after and sha(after)==(p/'ok').read_text()
assert conf.read_bytes()==after and b'location ^~ /customer/checkout/' in after
subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
paths={}
for u,(k,owner,prev,h) in m.items():
 old=b/'public-deltas'/('pr122-locale21-'+owner)/k
 f=area/k
 assert f.resolve()==f and old.resolve()==old
 assert sha(f.read_bytes())==h and sha(old.read_bytes())==prev
 paths[u]=h
css='assets/public-controls-76561ab57a70.css'
paths['/'+css]=sha(zipfile.ZipFile(src).read(css))
host='xuanjunai.xin'
context=ssl.create_default_context()
pool=threading.local()
class Local(http.client.HTTPSConnection):
 def connect(self):
    self.sock=context.wrap_socket(socket.create_connection(('127.0.0.1',443),4),server_hostname=host)
def check(u):
 for _ in range(2):
    c=getattr(pool,'c',None) or Local(host,timeout=5,context=context)
    try:
        c.request('GET',u,headers={'User-Agent':'Xuanjun-Website-Check'})
        r=c.getresponse()
        ok=r.status==200 and sha(r.read())==paths[u]
        if ok:
            pool.c=c
            return True
    except (OSError,http.client.HTTPException):pass
    pool.c=None
    c.close()
 return False
with cf.ThreadPoolExecutor(4) as t:
 assert sum(t.map(check,paths))==1165
assert conf.read_bytes()==after
PY
