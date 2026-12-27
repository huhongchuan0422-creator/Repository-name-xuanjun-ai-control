#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import io,json,zipfile,subprocess
from pathlib import Path
from hashlib import sha256
pin='0f1eadb5477b24d75dedc572619babb24a6761a330706a1d79ee48dbd5bcf34d'
app=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('admin-'+pin)
raw=(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')).read_bytes()
if sha256(raw).hexdigest()!=pin or (state/'pending').exists():raise SystemExit(121)
plan=json.loads((state/'plan').read_bytes())
if plan['pin']!=pin:raise SystemExit(122)
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    def load(name):
        ns={'switch_guard_version':1,'__name__':name}
        exec(compile(z.read(name+'.py'),name,'exec'),ns)
        return ns,json.loads(z.read(name+'.json'))
    backend,bp=load('backend')
    front,fp=load('frontend')
def read(k):
    p=app/k
    if p.resolve()!=p or sha256(p.read_bytes()).hexdigest()!=plan['before'][k]:raise SystemExit(123)
    return p.read_bytes()
def verify(k,data):
    if sha256(data).hexdigest()!=plan['after'][k]:raise SystemExit(124)
web='deploy/pr122-customer-center/ui/management/'
before={n:read(web+n) for n in fp}
after=front['apply_upgrade'](before,fp)
if after!=front['apply_upgrade'](after,fp):raise SystemExit(125)
for n,data in after.items():verify(web+n,data)
srv=backend['apply_upgrade']({k:read(k) for k in backend['REQUIRED']},bp)
for n,data in srv.items():verify(n,data)
if srv!=backend['apply_upgrade'](srv,bp):raise SystemExit(126)
shared='scripts/community_saas_finance_authority.py'
if read(shared)!=srv[shared]:raise SystemExit(101)
k='scripts/enterprise_accounts.py'
nl=b'\r\n' if b'\r\n' in srv[k] else b'\n'
anchor=b"result['wallet']=wallet"
raw=read(k)
base=raw if b'\r' in raw else raw.replace(b'\n',b'\r\n')
projected=backend['wallet_only'](base)
injection=projected.split(anchor,1)[1].removesuffix(base.split(anchor,1)[1])
if b'bound_bank_rows(' not in injection:raise SystemExit(104)
if srv[k].count(injection)!=1:raise SystemExit(101)
if b'bank_reversal' not in srv['scripts/enterprise_statement.py']:raise SystemExit(112)
restored=srv[k].replace(injection,b'',1).replace(b'\n    install_session_guard(db)',b'',1).removesuffix(b'\n\n'+bp['sessionGuard']['code'].encode())
if restored!=base:raise SystemExit(102)
if (restored if b'\r' in raw else restored.replace(b'\r\n',b'\n'))!=raw:raise SystemExit(105)
if b'def install_session_guard(db)' not in srv[k]:raise SystemExit(103)
http='scripts/pr122_customer_http.py'
def remove_binding(data):
    lines=data.splitlines(keepends=True)
    pos=[i for i,l in enumerate(lines) if l.strip().startswith(b'center.management_workspace=')]
    if len(pos)!=1 or b"app.workspace_sources.get('capabilities')" not in lines[pos[0]+1]:raise SystemExit(119)
    if lines[pos[0]+2].strip()!=b"center.management_merchant=app.workspace_sources.get('community_management')":raise SystemExit(121)
    return b''.join(lines[:pos[0]]+lines[pos[0]+3:])
for key,(marker,extra) in backend['HISTORY_PATCH'].items():
    fixed=remove_binding(srv[key]) if key==http else srv[key]
    original=read(key)
    if fixed!=backend['project_history'](original,marker,extra):raise SystemExit(118)
    nl=b'\r\n' if b'\r\n' in original else b'\n'
    addition=extra.encode().replace(b'\n',nl)
    if fixed!=original and (fixed.count(addition)!=1 or fixed.replace(addition,b'',1)!=original):raise SystemExit(119)
if b'corporate_bank_receipts_v1' not in srv['scripts/wallet_statement.py']:raise SystemExit(120)
def modules(data):
    return data.split(b'/*modules*/',1)[1].split(b'/*endModules*/',1)[0]
catalog=modules(after['app.js'])
keys=[v['key'] for v in json.loads(catalog)]
if catalog!=modules(before['app.js']) or len(keys)!=len(set(keys)):raise SystemExit(117)
retired={'shot-analysis','subtitle-editor','parallel-translation'}
active=set(keys)-retired
expected='bc494f9a15740df08fd2009d7bf8ebda958056c4f5acdfca1fb946b311e8a25c'
if len(active)!=29 or sha256(chr(10).join(sorted(active)).encode()).hexdigest()!=expected:raise SystemExit(112)
if len(keys)!=32 or not retired<=set(keys):raise SystemExit(111)
if subprocess.run(['node','--check'],input=after['app.js'],capture_output=True,timeout=20).returncode:raise SystemExit(116)
if len(fp['app.css'])!=1:raise SystemExit(115)
old,new=fp['app.css'][0]
if not new.startswith(old):raise SystemExit(114)
extra=new[len(old):].encode()
css=after['app.css']
if not any(css.count(v)==1 and css.replace(v,b'',1)==before['app.css'] for v in (extra,extra.replace(b'\n',b'\r\n'))):raise SystemExit(113)
wallet='scripts/center_stored.py'
legacy=b',creditLimit=limit,creditAvailable=limit-used'
meter=srv[wallet]
if not meter.startswith(read(wallet).replace(legacy,b'')) or legacy in meter:raise SystemExit(105)
for fn in ('install_chat_billing','authorize_chat_wallet','charge_completed_chat','collect_chat_debt'):
    if meter.count(('def '+fn+'(').encode())!=1:raise SystemExit(106)
if b'prepaid_wallets=' not in srv['scripts/enterprise_bindings.py']:raise SystemExit(107)
for i,n in enumerate((*backend['REQUIRED'],*backend['OPTIONAL'],*(web+n for n in ('app.js','app.css','index.html')),'CUSTOMER_MANIFEST.json')):
    p=state/('before-'+str(i))
    if p.is_symlink() or (sha256(p.read_bytes()).hexdigest() if p.is_file() else None)!=plan['before'][n]:raise SystemExit(108)
listener='scripts/enterprise_listener.py'
if srv[listener].count(b'with scheduled_receipts(api,receipt_source):')!=1:raise SystemExit(104)
if srv['scripts/model_finance_host.py'].count(b'def scheduled_receipts(')!=1:raise SystemExit(109)
binding=srv['scripts/enterprise_bindings.py']
for anchor in (b'_guarded(factory,key,uid,route,validate)', b'_guarded(factory,key,uid,source,validate)', b"raise Denied('MODEL_CREDENTIALS_CHANGED')"):
    if binding.count(anchor)!=1:raise SystemExit(110)
if b'summary.textContent=amount.value' not in after['app.js'] or b'max-height:34dvh' not in css:raise SystemExit(115)
if b'receipt_source=finance_directory()' not in srv[listener]:raise SystemExit(104)
if b'class FinanceDirectory:' not in srv['scripts/model_finance_host.py']:raise SystemExit(109)
if not all(marker in srv['scripts/model_finance_host.py'] for marker in (b'FINANCE_PROVIDER_INCOMPLETE',b'self._check_mount()',b'out[org]=None if org in out else row')):raise SystemExit(109)
import sqlite3
def db():
    return sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True,timeout=3)
for downgrade in (False,True):backend['compatible'](db,downgrade)
raise SystemExit(0)
PY
