#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,subprocess,urllib.request
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-first-five-be9b5c17'
prior=base/'releases/pr122-website-domain-brand-20261212-01'
target=base/'releases'/name
receipt=base/'transactions'/(name+'.json')
if (base/'current').resolve()!=prior or json.loads(receipt.read_bytes())['state']!='PREPARED': raise SystemExit(41)
publisher=Path('/usr/local/libexec/pr122_website_release.py')
if hashlib.sha256(publisher.read_bytes()).hexdigest()!='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895': raise SystemExit(42)
cmd=['/usr/bin/python3','-B',str(publisher)]
args=['--webroot-base',str(base),'--transaction-id',name,'--release-id',name]
def call(action): subprocess.run(cmd+[action]+args,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True)
def nginx():
    for c in (['/usr/sbin/nginx','-t'],['/usr/bin/systemctl','reload','nginx']):
        subprocess.run(c,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True)
def web(root,routes):
    for url,rel in routes:
        with urllib.request.urlopen('https://xuanjunai.xin'+url,timeout=5) as r:
            if r.read(2_000_001)!=(root/'public'/rel).read_bytes(): raise RuntimeError('PUBLIC_MISMATCH')
try:
    call('activate')
    nginx()
    web(target,[('/','index.html'),('/downloads/','downloads/index.html'),('/en/downloads/','en/downloads/index.html'),('/zh-cn/projects/geo-growth/','zh-cn/projects/geo-growth/index.html'),('/en/projects/geo-growth/','en/projects/geo-growth/index.html'),('/sitemap.xml','sitemap.xml')])
    call('check')
except Exception:
    try:
        if (base/'current').resolve()==target:
            state=json.loads(receipt.read_bytes())['state']
            if state in {'ACTIVATION_INTENT','UNKNOWN_AFTER_ACTIVATE'}: call('reconcile')
            call('rollback')
            nginx()
            web(prior,[('/','index.html')])
        if (base/'current').resolve()!=prior: raise RuntimeError('ROLLBACK_POINTER')
    except Exception: raise SystemExit(44)
    raise SystemExit(43)
print('PR122_FIRST_FIVE_PRODUCTION_CHECKED')
PY
