#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,subprocess,time,urllib.request
from pathlib import Path
b=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-orbit21-e0ea8925-r2'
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

import stat,tempfile,os
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
p=Path('/var/lib/xj-cloud-release-intake/orbit21-e0ea8925-routes')
assert p.resolve()==p and p.stat().st_uid==0 and stat.S_IMODE(p.stat().st_mode)==0o700
before=(p/'vhost.before').read_bytes()
after=(p/'vhost.after').read_bytes()
assert sha(conf)==sha(p/'vhost.before')=='68cebf4b4462bfe70cdd1b277afa44887ab1b904edea3d21519c8ad36d356ed5'
assert sha(p/'vhost.after')==(p/'ok').read_text()
root=b'    root /var/www/wenwenwenyiyiyi.work/current/public;'

routes={'/global-orbit/'+f:'/global-orbit/'+(f or 'index.html') for f in ['','orbit-e799.js','orbit-e799.css']}
route=''.join('\n    location = '+k+' { limit_except GET { deny all; } try_files '+v+' =404; }' for k,v in routes.items()).encode()

assert after==before.replace(root,root+route,1)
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

for path,fn in routes.items():
    assert (new/'public'/fn[1:]).read_bytes()==(b/'releases/pr122-orbit21-e0ea8925/public'/fn[1:]).read_bytes()
try:
    call('activate')
    set_conf(before,after)
    reload()
    time.sleep(1)
    for loc in ('','orbit-e799.css','orbit-e799.js'): web(new,loc)
    call('check',['--bundle',str(bundles[0]),'--approved-package-manifest-sha256',r['package_manifest_sha256']])
except Exception:
    if conf.read_bytes()==after:set_conf(after,before)
    if (b/'current').resolve()==new:
        if json.loads(receipt.read_bytes())['state'] in ('ACTIVATION_INTENT','UNKNOWN_AFTER_ACTIVATE'): call('reconcile')
        call('rollback')
        reload()
    if (b/'current').resolve()!=old: raise SystemExit(44)
    raise SystemExit(43)
