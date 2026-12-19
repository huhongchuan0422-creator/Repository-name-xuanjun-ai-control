#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,subprocess,time,urllib.request,zipfile,concurrent.futures as cf
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
sha=lambda b:hashlib.sha256(b).hexdigest()
pin='43a4d9ebbf28a438c5d5504dda67bc70949851c390088140d355dbb3ad216ed4'
name='pr122-locale21-'+pin[:12]
prior=base/'releases/pr122-orbit21-e0ea8925-r2'
target=base/'releases'/name
current=base/'current'
receipt=base/'transactions'/(name+'.json')
bundle=Path('/var/lib/xj-cloud-release-intake')/name/'bundle'
manifest=sha((bundle/'PACKAGE_MANIFEST.json').read_bytes())
publisher=Path('/usr/local/libexec/pr122_website_release.py')
assert sha(publisher.read_bytes())=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert p.resolve()==p and sha(p.read_bytes())==pin
rows=json.loads(zipfile.ZipFile(p).read('delta.json'))['files']
assert current.resolve()==prior and json.loads(receipt.read_bytes())['state']=='PREPARED'
for r in rows:
    old=prior/'public'/r['path']
    assert (sha(old.read_bytes()) if old.exists() else None)==r['before']
    assert sha((target/'public'/r['path']).read_bytes())==r['sha256']
def release(stage):
    args=['/usr/bin/python3','-B',str(publisher),stage,'--webroot-base',str(base),'--transaction-id',name,'--release-id',name]
    if stage=='check':args+=['--bundle',str(bundle),'--approved-package-manifest-sha256',manifest]
    subprocess.run(args,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
def verify(job):
    root,url,key=job
    expected=(root/'public'/key).read_bytes() if key else orbit
    for n in range(3):
        try:
            req=urllib.request.Request('https://xuanjunai.xin'+url,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Release-Check'})
            with urllib.request.urlopen(req,timeout=3) as res:
                assert res.status==200 and res.geturl()==req.full_url
                assert res.read(len(expected)+1)==expected
                if 'geo-growth/' in url:assert 'noindex' not in res.headers.get('X-Robots-Tag','').lower()
            return
        except Exception:
            if n==2:raise
            time.sleep(0.6)
routes=['/','/sitemap.xml','/zh-cn/','/en/','/fr/','/ar/','/fr/marketplace/','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/','/ar/projects/geo-growth/','/fr/solutions/customer-service-sales/','/ja/guides/buying-fees/','/de/capabilities/approval-task-routing/','/downloads/','/global-orbit/']
with urllib.request.urlopen('https://xuanjunai.xin/global-orbit/',timeout=7) as res:
    orbit=res.read(5000001)
    assert res.status==200 and 0<len(orbit)<5000001 and b'Global Ecosystem' in orbit
jobs=[(target,u,None if u=='/global-orbit/' else u[1:]+('index.html' if u.endswith('/') else '')) for u in routes]
jobs.extend((target,'/'+r['path'],r['path']) for r in rows if r['path'].startswith('assets/'))
for _,_,k in jobs:assert not k or (target/'public'/k).is_file(),k
assert current.resolve()==prior
try:
    release('activate')
    assert current.resolve()==target
    with cf.ThreadPoolExecutor(6) as pool:list(pool.map(verify,jobs))
    release('check')
except BaseException:
    if current.resolve()==target:
        if json.loads(receipt.read_bytes())['state'] in ('ACTIVATION_INTENT','UNKNOWN_AFTER_ACTIVATE'):release('reconcile')
        release('rollback')
    assert current.resolve()==prior
    verify((prior,'/','index.html'))
    raise
assert current.resolve()==target
PY
