#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
"""637 staged package readback. 0: exact 5c + both archives verified, no additional
Center unit or callback call site in the deployed scripts. 65..67 report presence.
201..207 invalid inputs. No runtime data exported."""
import ast, fcntl, hashlib, json, os, stat, subprocess
from pathlib import Path
base=Path('/usr/local/lib/xuanjun-customer-center')
pin='5c659e552c399a1d42c40aec6399de94b2ff5faa491d0727eb1e44e109186004'
archive='bb4bc1119142b4af06c26985a3ff126c6dbcb716c81a837b55e3bbbba6700a78'
sha=lambda b:hashlib.sha256(b).hexdigest()
def read(p):
    if p.resolve(strict=True)!=p: raise ValueError()
    with os.fdopen(os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as h:
        s=os.fstat(h.fileno())
        if not stat.S_ISREG(s.st_mode) or s.st_size>8000000: raise ValueError()
        return h.read(8000001)
def state():
    raw=subprocess.check_output(['/usr/bin/systemctl','show','xuanjun-customer-center.service','-p','MainPID','-p','InvocationID','-p','ActiveState'],text=True)
    return dict(x.split('=',1) for x in raw.splitlines() if '=' in x)
def matches(p,digest):
    return p.exists() and sha(read(p))==digest
def inspect():
    a=state()
    if a['ActiveState']!='active' or int(a['MainPID'])<2:return 220
    cmd=(Path('/proc')/a['MainPID']/'cmdline').read_bytes().split(bytes(1))
    manifest=read(base/'CUSTOMER_MANIFEST.json')
    plan=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('admin-'+pin)/'plan'
    rec=json.loads(read(plan)) if plan.exists() else {}
    flags=int(rec.get('pin')==pin and rec.get('after',{}).get('CUSTOMER_MANIFEST.json')==sha(manifest))
    rows=json.loads(manifest)['files']
    named={'scripts/pr122_customer_ops.py':'37f8475de7738926b36b324b53e79f39f7749ab6909b63e6882ca59c8c5ec353','scripts/shanghai_key_loader.py':'7d8702933463075ba322b39df43a8a46151b0ebc0404dc5f3b3eb5f234df2e85'}
    if all(matches(base/n,d) and [r['sha256'] for r in rows if r['path']==n]==[d] for n,d in named.items()): flags|=2
    if any(matches(Path(folder)/(prefix+archive+'.zip'),archive) for folder in ('/srv/xj-shanghai-publish/registered-incoming','/var/lib/xj-cloud-release-intake/verified') for prefix in ('ops-','')): flags|=4
    launch='c0aefa8cafed3696d690a1b6135b7d1136a7ad6f8486a732bd427fd63fd5123f'
    parts={'shanghai_5c_registered_boot.py':'bc8080e27993c6c8c384e3f49015400a0b8113ee5bb31ad5bd104ea50c39e5dc','shanghai_boot_source_next.py':'db1dc01e3fc3f2c8a9b1fd58d912aae49120264834da3c60f09fa65c574bd160'}
    import io,zipfile
    incoming=Path('/srv/xj-shanghai-publish/registered-incoming')
    data=read(incoming/('ops-'+launch+'.zip'))
    if sha(data)!=launch or flags!=7: return 201
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        if sorted(z.namelist())!=sorted(parts): return 202
        for n,digest in parts.items():
            raw= z.read(n)
            if sha(raw)!=digest:return 203
            compile(raw,n,'exec')
    with zipfile.ZipFile(io.BytesIO(read(incoming/('ops-'+archive+'.zip')))) as z:
        if sorted(z.namelist())!=['shanghai_key_registration/__init__.py','shanghai_key_registration/key_status_transport.py']:return 204
        for n in z.namelist():compile(z.read(n),n,'exec')
    raw=read(base/'boot.py')
    if sha(raw)!='2525d23b52531b60d76b6926fde00738ed80570af070d8c0f89421dbb4f4bb71':return 205
    units=subprocess.check_output(['/usr/bin/systemctl','list-unit-files','--type=service','--no-legend','--plain'],text=True)
    import re
    alternate=[s.split()[0] for s in units.splitlines() if s.strip() and re.fullmatch(r'(xj|xuanjun)-[a-z0-9-]*center[a-z0-9-]*\.service',s.split()[0]) and s.split()[0]!='xuanjun-customer-center.service']
    sources=[]
    for row in rows:
        name=row['path']
        if not name.startswith('scripts/') or not name.endswith('.py') or row['size']>2000000:continue
        path=base/name
        if base not in path.resolve().parents:return 206
        raw=read(path)
        if sha(raw)!=row['sha256']:return 207
        if b'management_key_source' not in raw:continue
        for c in ast.walk(ast.parse(raw)):
            if isinstance(c,ast.keyword) and c.arg=='management_key_source':sources.append(name)
    if a!=state():return 220
    # Report availability only. No new process, sockets, keys or service change.
    if not alternate and not sources:return 0
    return 64+int(bool(alternate))+2*int(bool(sources))
try:
    with open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb') as lock:
        fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
        result=inspect()
except BlockingIOError: result=221
except Exception: result=222
raise SystemExit(result)
PY
