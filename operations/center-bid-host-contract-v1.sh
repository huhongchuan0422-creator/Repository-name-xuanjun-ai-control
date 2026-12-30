#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
# Check deployment contract metadata only. Do not import or run the service.
from pathlib import Path
import hashlib,json
base=Path('/usr/local/lib/xuanjun-customer-center')
index=base/'CUSTOMER_MANIFEST.json'
before=index.read_bytes()
files={i['path']:i['sha256'] for i in json.loads(before)['files']}
def source(name):
    key='scripts/'+name+'.py'
    if key not in files:return ''
    p=base/key
    if p.resolve()!=p:raise SystemExit(47)
    raw=p.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=files[key]:raise SystemExit(48)
    return raw.decode('utf-8')
http=source('pr122_customer_http')
registered=source('saas_registered_site')
workspace=source('workspace')
core=source('pr122_customer_core')
if before!=index.read_bytes() or not all((http,workspace,core)):raise SystemExit(49)
flags=[
'def bound_workspace_sources(' in http,
'saas_factory' in http,
'def view_projects(' in registered and 'view_projects(' in http,
'registered_customer_projects' in registered and bool(source('registered_customer_projects')),
'def customer_scope(' in workspace,
'def import_authority(' in core and 'AUTHORITY_REPLAY' in core,
]
raise SystemExit(100+sum(1<<i for i,x in enumerate(flags) if x))
PY
