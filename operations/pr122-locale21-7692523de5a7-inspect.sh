#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,http.client,json,os,concurrent.futures as cf,re,time
from pathlib import Path
pin='7692523de5a7fb46bf9b9842fb9a4ba166cb21dd554b89d30063be6f493031f0'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
assert hashlib.sha256(Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_bytes()).hexdigest()==(p/'ok').read_text()
area=Path('/var/www/wenwenwenyiyiyi.work/public-deltas')/job
rules=json.loads((p/'routes.json').read_bytes())
urls=list(rules['routes'])
def batch(seq):
    c=http.client.HTTPSConnection('xuanjunai.xin',timeout=4)
    n=0;bad=[];menus=0
    for path in seq:
        key=rules['routes'][path]
        assert re.fullmatch('/[a-z0-9./-]+',path)
        expected=(area/key).read_bytes()
        for i in range(2):
            try:
                c.request('GET',path,headers={'User-Agent':'Xuanjun-Web-Release/1.0'})
                r=c.getresponse();v=r.read(2000000)
                if r.status==200 and v==expected and 'noindex' not in r.getheader('X-Robots-Tag','').lower():
                    n+=1
                    if key.endswith('.html') and v.count(b'hreflang=')>=21:menus+=1
                    break
                status=r.status
            except Exception as e:
                status=type(e).__name__;c.close()
        else:bad.append([path,status])
    c.close()
    return n,bad,menus
with cf.ThreadPoolExecutor(5) as pool:res=list(pool.map(batch,[urls[i::5] for i in range(5)]))
fail=[x for r in res for x in r[1]]
record={'stage':'checked','state':'complete','status':dict(exact=sum(r[0] for r in res),language=sum(r[2] for r in res),attempted=len(urls),failures=len(fail),sample=fail[:5])}
fd=os.open('/tmp/'+job+'-audit.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as f:f.write(json.dumps(record)+'\n')
assert not fail
PY
