#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os, stat, subprocess, shlex, re
from pathlib import Path
unit='xuanjun-customer-center.service'
def show(k):
    return subprocess.check_output(['/usr/bin/systemctl','show',unit,'--property='+k,'--value'],stderr=subprocess.DEVNULL,timeout=8,text=True).strip()
observed={}
def flag(k,ok):
    observed[k]=bool(ok)
    print(k+'='+str(int(bool(ok))))
def exists(p):
    try:
        return stat.S_ISREG(p.lstat().st_mode)
    except OSError:
        return False
pid=int(show('MainPID'))
flag('ACTIVE',pid>1 and show('ActiveState')=='active')
args=show('ExecStart')
spec=show('LoadCredential')
directory=None
if pid>1:
    words=[os.fsdecode(x) for x in Path('/proc',str(pid),'cmdline').read_bytes().split(b'\0') if x]
    for i,w in enumerate(words):
        if w.startswith('--authority-directory='):directory=w.split('=',1)[1]
        if w=='--authority-directory' and i+1<len(words):directory=words[i+1]
    for w in shlex.split(show('Environment')):
        k,_,v=w.partition('=')
        if k.endswith('AUTHORITY_DIRECTORY'):directory=v
flag('AUTHORITY_ARG',directory)
flag('ENTRY',any(k in args for k in ('registered_site_config','registered_site_entry')))
for k in ('founder','authorize_change','website'):
    flag('ARG_'+k,k in args)
if directory and re.fullmatch('/[A-Za-z0-9_./-]+',directory):
    p=Path(directory)/'site.json'
    flag('SITE_ROOT',exists(p) and p.resolve()==p and p.lstat().st_uid==0 and not p.lstat().st_mode&0o022)
else:
    print('SITE_ROOT=UNKNOWN')
base=Path('/run/credentials')/unit
for name in ('status','scope'):
    for suffix in ('.ca','.key','.crt'):
        key=name+suffix
        flag(key,exists(base/key))
        flag(key+'_unit',key in spec)
flag('STABLE',int(show('MainPID'))==pid)
if not observed['STABLE'] or not observed['ACTIVE']:
    raise SystemExit(125)
# Missing-service bitmask. Collect status only. No authorization values.
checks=[observed['AUTHORITY_ARG'],observed.get('SITE_ROOT',False),observed['ENTRY'],
        all(observed['status'+s] for s in ('.ca','.key','.crt')),
        all(observed['scope'+s] for s in ('.ca','.key','.crt')),
        observed['ARG_founder'] and observed['ARG_authorize_change'],observed['ARG_website']]
missing=sum(1<<i for i,ok in enumerate(checks) if not ok)
raise SystemExit(91 if missing==127 else (200 if missing==91 else missing))
PY
