#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
"""Read only the release manifest and the two installed code contracts."""
import ast, fcntl, hashlib, json, os, stat, subprocess
from pathlib import Path
base=Path('/usr/local/lib/xuanjun-customer-center')
pin='5c659e552c399a1d42c40aec6399de94b2ff5faa491d0727eb1e44e109186004'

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
    named={'scripts/admin_step.py':'a13f6ee100602eeace21d4acda969ff9b55e2dd5ab9c340d38518f62a5efb8d5','scripts/media_store.py':'2114d5463d8e77cc22829123087d090cf8fc41847839f256b53d35b931ecab35'}
    for j,(name,value) in enumerate(named.items(),1):
        if [r['sha256'] for r in rows if r['path']==name]==[value] and matches(base/name,value):flags|=1<<j
    if any(r.get('path')=='scripts/catalog-origin.json' and matches(base/r['path'],r.get('sha256')) for r in rows):flags|=8
    functions=set()
    import re
    for f in rows:
        name=f.get('path','')
        if not re.fullmatch(r'scripts/[A-Za-z_][A-Za-z0-9_]*\.py',name):continue
        value=read(base/name)
        if sha(value)!=f.get('sha256'):return 194
        if b'read_verified_' not in value:continue
        functions.update(node.name for node in ast.walk(ast.parse(value)) if isinstance(node,ast.FunctionDef))
    if 'read_verified_media_receipts' in functions:flags|=16
    if 'read_verified_signup_pending' in functions:flags|=32
    if a!=state() or sha(read(base/'CUSTOMER_MANIFEST.json'))!=sha(manifest):return 195
    return 0 if flags==63 else 64+flags
try:
    with open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb') as lock:
        fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
        result=inspect()
except BlockingIOError: result=221
except Exception: result=222
raise SystemExit(result)
PY
