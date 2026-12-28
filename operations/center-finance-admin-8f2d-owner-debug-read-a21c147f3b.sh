#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - 508bacd4582879a7ee661e9c28cd944034785e3c69af8dff4800e6e1dc74c04a verify <<'PY'
from pathlib import Path
from hashlib import sha256
import io,json,sys,zipfile,stat
def register(ns,c,params,action):
    import json,secrets
    db=c.db
    need=ns['need']
    key='owner_credit_v1'
    actor='system_owner_credit_registry'
    add='DIRECT_CREDIT_ASSIGNED'
    remove='DIRECT_CREDIT_REMOVED'
    need(action in ('grant','revoke'),89)
    # The original verify checks the existing journal, account status and all three grants.
    if action=='grant':
        ns['verify_three'](c,params,'verify')
    uid=ns['subject'](c,params,'verify')
    if c.db.execute('PRAGMA query_only').fetchone()[0]!=1:sys.exit(121)
    if c.db.execute('SELECT v FROM settings WHERE k=?',(key,)).fetchone():sys.exit(122)
    if c.db.execute('SELECT 1 FROM audit WHERE actor=? AND object_id GLOB ?',(actor,params['request']+':*')).fetchone():sys.exit(123)
















































pin,mode=sys.argv[1:]
try:
    path=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
    if path.resolve()!=path or not path.is_file() or path.stat().st_mode&2 or path.stat().st_size>65536:
        sys.exit(80)
    raw=path.read_bytes()
    if sha256(raw).hexdigest()!=pin:sys.exit(81)
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        entries=z.infolist()
        if (len(entries)!=3 or z.comment or set(z.namelist())!={'bank_role_three.py','role.json','manifest.json'}
                or sum(e.file_size for e in entries)>65536
                or not all(e.filename==e.orig_filename and stat.S_ISREG(e.external_attr>>16)
                    and e.compress_type==8 and not (e.flag_bits or e.comment or e.extra) for e in entries)):
            sys.exit(82)
        parts={k:z.read(k) for k in ('bank_role_three.py','role.json')}
        manifest={k:{'sha256':sha256(v).hexdigest(),'size':len(v)} for k,v in parts.items()}
        if json.loads(z.read('manifest.json'))!=dict(format='xj-center-bank-three-v1',files=manifest):sys.exit(83)
    ns={'__name__':'private_role'}
    exec(compile(parts['bank_role_three.py'],'role-operation','exec'),ns)

    if mode!='verify':sys.exit(88)
    action='grant'
    ns['verify_three']=ns['operate']
    def owner_only(c,params,m):
        if m!='verify':sys.exit(88)
        if action=='grant':
            from scripts import owner_credit
        register(ns,c,params,action)
    previous=ns['sealed']
    def sealed_once(path):
        # Original loader already holds the deployment lock here.
        if action=='grant' and path==ns['APP']/'CUSTOMER_MANIFEST.json':
            state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219/admin-8f2d33b0ddec71ed4d6bba98b3477a94b27e8003be5e04cf18179dfdeceee562')
            if (state/'pending').exists():sys.exit(97)
            plan=json.loads(previous(state/'plan'))
            if plan['pin']!='8f2d33b0ddec71ed4d6bba98b3477a94b27e8003be5e04cf18179dfdeceee562':sys.exit(98)
            for name in ('scripts/owner_credit.py','scripts/user_directory.py','scripts/corporate_bank.py'):
                if plan['after'][name]!=sha256(previous(ns['APP']/name)).hexdigest():sys.exit(99)
        return previous(path)
    ns['sealed']=sealed_once
    ns['operate']=owner_only
    ns['main'](json.loads(parts['role.json']),'verify')

except Exception as exc:
    import traceback
    frames=traceback.extract_tb(exc.__traceback__)
    lines=[f.lineno for f in frames if f.filename=='<stdin>']
    sys.exit(130+min(lines[-1],110) if lines else 241)
PY
