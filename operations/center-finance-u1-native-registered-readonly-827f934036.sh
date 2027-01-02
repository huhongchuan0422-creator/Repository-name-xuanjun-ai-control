#!/bin/bash
set -euo pipefail
umask 077
# Only the approved release metadata, installed source pins and registered package.
# No process environments, credentials, account records or log reads. Exit codes:
# 10..21 failed stage. 128..191 verified stage, archive, runtime and authority-free
# launch metadata. Bits 1=project leaves 2=HTTP expected 4=core expected
# 8=manifest expected 16=controller pins for http+manifest 32=controller core pin.
/usr/bin/python3 -IB - <<'PY'
import hashlib,io,json,os,re,stat,subprocess,zipfile
from pathlib import Path as P
drop=P('/etc/systemd/system/xuanjun-customer-center.service.d/96-center-registered-api.conf')
app=P('/usr/local/lib/xuanjun-customer-center')
core='scripts/pr122_customer_core.py'
http='scripts/pr122_customer_http.py'
manifest='CUSTOMER_MANIFEST.json'
pins={http:'598d7fe27d22f7c204fc5e96d16a55904c10869837e798da0fb93bbaa2074668',
      core:'3f0e596a2b89dde69478f935ac26212b1c64c11c1469464a6fa648c6bf845824',
      manifest:'ea4847951834fcbfa3ddb7da903adf5a67b4648e5fdc1da2715e0ea7b26d24f4'}
project=['scripts/admin_step.py','scripts/quota_pool.py','deploy/pr122-customer-center/ui/management/app.js']

def check(ok):
    if not ok:raise ValueError()

def sha(data):return hashlib.sha256(data).hexdigest()

def trusted(path,directory=False):
    st=path.lstat()
    check(path.resolve()==path and st.st_uid==0 and not st.st_mode&0o022)
    if directory:check(stat.S_ISDIR(st.st_mode));return
    check(stat.S_ISREG(st.st_mode) and 0<st.st_size<=8*1024*1024)
    return path.read_bytes()

def packet(raw,outer=False):
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        keys=z.namelist()
        check(len(keys)==len(set(keys)) and sum(d.file_size for d in z.infolist())<8*1024*1024)
        pattern=r'(?:(?:initial|registered)/)?[a-zA-Z0-9_.-]+' if outer else r'[a-zA-Z0-9_.-]+'
        check(all(re.fullmatch(pattern,k) and k.split('/')[-1] not in ('.','..') for k in keys))
        data={k:z.read(k) for k in keys}
        check(json.loads(data['pins.json'])=={k:sha(v) for k,v in data.items() if k!='pins.json'})
        return data

def launch():
    raw=subprocess.check_output(['/usr/bin/systemctl','show','xuanjun-customer-center.service',
        '--property=ActiveState,SubState,NeedDaemonReload,ExecMainStartTimestampMonotonic,DropInPaths,ExecStart'],
        timeout=6,env={'LC_ALL':'C'},stderr=subprocess.DEVNULL).decode()
    d=dict(x.split('=',1) for x in raw.splitlines() if '=' in x)
    check(d['ActiveState']=='active' and d['SubState']=='running' and d['NeedDaemonReload']=='no')
    check(str(drop) in d['DropInPaths'].split())
    paths=set(re.findall(r'(?:^|[=\s])(/[A-Za-z0-9_./@+-]+/(?:crm1533-existing-api|center_registered_supervisor|personal_supervisor|personal_management_entry)\.py)(?=[\s;}]|$)',d['ExecStart']))
    check(len(paths)==1)
    return P(paths.pop()),d['ExecMainStartTimestampMonotonic']

step=10
try:
    entry,stamp=launch()
    root=entry.parent
    trusted(root,True)
    check(root.name.endswith('-runtime'))
    step=11
    source=root.with_name(root.name[:-8])
    trusted(source,True)
    plan=json.loads(trusted(source/'plan.json'))
    step=12
    files=plan['files']
    check(files in ([http,manifest],project+[http,manifest]))
    flags=int(len(files)>2)
    check(len(files)==len(plan['before'])==len(plan['after']))
    for i,k in enumerate(files):
        name=P(k).name
        prior='prior-http.py' if k==http else 'prior-'+name
        check(sha(trusted(source/prior))==plan['before'][i])
        check(sha(trusted(source/name))==plan['after'][i]==sha(trusted(app/k)))
    check(all(sha(trusted(app/k))==p for k,p in pins.items()))
    step=13
    check(json.loads(trusted(source/'http-switch.json'))=={k:plan[k] for k in ('files','before','after')})
    step=14
    archive=trusted(source/'owner-service.zip')
    check(sha(archive)==plan['archive'])
    outer=packet(archive,True)
    inner=outer['supervisor-bundle.zip']
    capsule=packet(inner)
    step=15
    check(all(trusted(root/k)==v for k,v in capsule.items()))
    step=16
    journal=json.loads(trusted(root.parent/('.center-api-'+sha(inner)+'.json')))
    check(journal['archive']==sha(inner) and journal['bundle']==str(root) and journal['drop']==str(drop))
    check(journal['drop_sha']==sha(trusted(drop)))
    step=17
    expected=json.loads(capsule['expected.json'])
    check(all(re.fullmatch(r'(?:scripts/[A-Za-z0-9_.-]+|CUSTOMER_MANIFEST.json|deploy/pr122-customer-center/ui/management/(?:index.html|app.js|app.css))',k)
              and sha(trusted(app/k))==v for k,v in expected.items()))
    for k,n in [(http,2),(core,4),(manifest,8)]:
        if k in expected:flags|=n
    step=18
    scopes=[]
    for phase in ('initial','registered'):
        code=outer[phase+'/center_api_unit.py']
        check(code.count(sha(inner).encode())==1)
        scope=set()
        for k,pin in pins.items():
            found=re.findall(rb"""['"]"""+re.escape(k.encode())+rb"""['"]\s*:\s*['"]([a-f0-9]{64})['"]""",code)
            if found:
                check(found==[pin.encode()])
                scope.add(k)
        scopes.append(scope)
    check(scopes[0]==scopes[1])
    if {http,manifest}<=scopes[0]:flags|=16
    if core in scopes[0]:flags|=32
    step=19
    check(launch()==(entry,stamp))
    raise SystemExit(128+flags)
except Exception:
    raise SystemExit(step) from None
PY
