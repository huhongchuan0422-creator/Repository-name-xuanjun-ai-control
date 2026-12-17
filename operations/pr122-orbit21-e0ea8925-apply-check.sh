#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,subprocess,time,urllib.request
from pathlib import Path
b=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-orbit21-e0ea8925'
old=b/'releases/pr122-geo-robots-d8a28b1a'
new=b/'releases'/name
receipt=b/'transactions'/(name+'.json')
r=json.loads(receipt.read_bytes())
assert r['state']=='PREPARED' and (b/'current').resolve()==old
pub=Path('/usr/local/libexec/pr122_website_release.py')
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(pub)=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895'
assert sha(old/'release-metadata/inline-csp.conf')==sha(new/'release-metadata/inline-csp.conf')
expected=r['trusted_input_identities']['PACKAGE_MANIFEST.json']
bundles=[]
for p in Path('/var/lib/xj-cloud-release-intake').glob(name+'-*/bundle/PACKAGE_MANIFEST.json'):
    s=p.stat()
    if (s.st_dev,s.st_ino)==(expected['device'],expected['inode']) and sha(p)==r['package_manifest_sha256']: bundles.append(p.parent)
assert len(bundles)==1
args=['--webroot-base',str(b),'--release-id',name,'--transaction-id',name]
def run(cmd):
    subprocess.run(cmd,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True)
def call(action,extra=()):
    run(['/usr/bin/python3','-B',str(pub),action]+args+list(extra))
def reload():
    run(['/usr/sbin/nginx','-t'])
    run(['/usr/bin/systemctl','reload','nginx'])
def web(target,leaf):
    url='https://xuanjunai.xin/global-orbit/'+leaf
    p=target/'public/global-orbit'/(leaf or 'index.html')
    assert sha(p)=={'index.html': 'e0ea8925011124b9992a92363a4d46a0e0cf34180fdf19adcb9eaa258918202e', 'orbit-e799.css': '72767defef536d2872b3fd879f12dfb38295d2eeaa4fe7ecdd276f1be1726803', 'orbit-e799.js': '96628db35829a5ab70febe2746cada22ed1a702ed754359f4a79a9a9ceaeaf7f'}[p.name]
    for i in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url,headers={'Cache-Control':'no-cache'}),timeout=4) as q:
                body=q.read(2_000_001)
                if q.status==200 and q.geturl()==url and body==p.read_bytes() and 'noindex' not in q.headers.get('X-Robots-Tag','').lower(): return
        except OSError: pass
        time.sleep(1)
    raise RuntimeError('ORBIT_'+leaf)
try:
    call('activate')
    reload()
    for loc in ('','orbit-e799.css','orbit-e799.js'): web(new,loc)
    call('check',['--bundle',str(bundles[0]),'--approved-package-manifest-sha256',r['package_manifest_sha256']])
except Exception:
    if (b/'current').resolve()==new:
        if json.loads(receipt.read_bytes())['state'] in ('ACTIVATION_INTENT','UNKNOWN_AFTER_ACTIVATE'): call('reconcile')
        call('rollback')
        reload()
    if (b/'current').resolve()!=old: raise SystemExit(44)
    raise SystemExit(43)
