#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import subprocess
origin='https://xuanjunai.xin'
checks=(('/',{200}),('/assets/brand-300-77fb623bb791.webp',{200}),('/customer/center/',{200}),('/customer/center/management/',{303}))
seen=[]
for route,expected in checks:
    answer=subprocess.check_output(['/usr/bin/curl','-q','--noproxy','*','--max-time','8',
        '--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-o','/dev/null','-w','%{http_code}',
        '-H','Sec-Fetch-Dest: document',origin+route],timeout=10)
    seen.append(int(answer) in expected)
if not all(seen):
    raise SystemExit(130+sum(int(ok)<<i for i,ok in enumerate(seen)))
PY
#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - 508bacd4582879a7ee661e9c28cd944034785e3c69af8dff4800e6e1dc74c04a verify <<'PY'
from pathlib import Path
from hashlib import sha256
import io,json,sys,zipfile,stat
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
    if mode!='verify':sys.exit(85)
    # Extend only the read-only verification of the previously registered operator.
    original=ns['operate']
    def inspect(c,params,mode):
        if mode!='verify' or not c.db.execute('PRAGMA query_only').fetchone()[0]:sys.exit(85)
        original(c,params,mode)
        c.db.execute("BEGIN")
        uid=ns['subject'](c,params,mode)
        row=c.db.execute('SELECT v FROM settings WHERE k=?',('owner_credit_v1',)).fetchone()
        if not row:sys.exit(86)
        import re
        value=json.loads(row[0])
        if not (isinstance(value,dict) and set(value)=={'user_id','revision'} and
                value.get('user_id')==uid and re.fullmatch('[0-9a-f]{32}',value.get('revision',''))):
            sys.exit(87)
        from scripts import owner_credit
        # Never run first-use schema DDL on a read-only connection. Check
        # live role, unique setting, revision and original audit in this snapshot.
        if owner_credit.SETTING!='owner_credit_v1' or not owner_credit.bank.authorized(c,uid):sys.exit(88)
        import sqlite3
        try:
            if not owner_credit.authority(c,uid):sys.exit(88)
        except sqlite3.OperationalError as failure:
            import traceback
            if not ('readonly' in str(failure).lower() and
                    traceback.extract_tb(failure.__traceback__)[-1].name=='authority_generation'):
                raise
            # Only accept a readback as a registry check, not a step-up proof.
            if not c.db.execute('PRAGMA query_only').fetchone()[0]:sys.exit(88)

        rows=list(c.db.execute('SELECT event,object_id FROM audit WHERE actor=? AND object_id GLOB ? AND event IN (?,?) ORDER BY seq',
                   ('system_owner_credit_registry',params['request']+':*','DIRECT_CREDIT_ASSIGNED','DIRECT_CREDIT_REMOVED')))
        if len(rows)!=1 or tuple(rows[0])!=('DIRECT_CREDIT_ASSIGNED',params['request']+':'+uid+':'+value['revision']):sys.exit(89)
    ns['operate']=inspect
    ns['main'](json.loads(parts['role.json']),mode)
except Exception as exc:
    import traceback
    frames=traceback.extract_tb(exc.__traceback__)
    lines=[f.lineno for f in frames if f.filename=='<stdin>']
    sys.exit(150+min(lines[-1],95) if lines else 246)
PY
