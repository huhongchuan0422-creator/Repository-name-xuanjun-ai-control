#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
"""Read-only checks. Emit no configuration, arguments or application data.
Exit 0 is all seven confirmed, 1..127 is the sum of missing conditions.
1 exact app plan, 2 expected main and loader, 4 embedded archive in intake,
8 projected main caller in live boot, 16 host-supplied registration callback
in the launcher, 32 matching registration entry in release, 64 exact boot baseline.
A service change during inspection is 220, contention 221, invalid input 222.
"""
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
    p=base/'boot.py'
    raw=read(p)
    tree=ast.parse(raw)
    if os.fsencode(p) in cmd:
        if any(isinstance(n,ast.keyword) and n.arg=='management_key_source' for n in ast.walk(tree)):flags|=8
        if any(isinstance(n,ast.Call) and any(k.arg=='management_key_source' and not isinstance(k.value,ast.Constant) for k in n.keywords) for statement in tree.body if not isinstance(statement,(ast.FunctionDef,ast.ClassDef)) for n in ast.walk(statement)): flags|=16
        if sha(raw)=='2525d23b52531b60d76b6926fde00738ed80570af070d8c0f89421dbb4f4bb71': flags|=64
    if any(matches(d/'shanghai_5c_registered_boot.py','bc8080e27993c6c8c384e3f49015400a0b8113ee5bb31ad5bd104ea50c39e5dc') for d in (base,base/'scripts')): flags|=32
    return (127-flags) if a==state() else 220
try:
    with open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb') as lock:
        fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
        result=inspect()
except BlockingIOError: result=221
except Exception: result=222
raise SystemExit(result)
PY
