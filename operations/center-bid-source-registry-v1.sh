#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
# Check deployment contract metadata only. Do not import or run the service.
from pathlib import Path
import ast,hashlib,json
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
def keys(text, key):
    for stmt in ast.parse(text).body:
        if isinstance(stmt,ast.Assign) and any(getattr(t,'id',None)==key for t in stmt.targets):
            if isinstance(stmt.value,ast.Dict):
                return {x.value for x in stmt.value.keys if isinstance(x,ast.Constant)}
    return None
bundles=source('saas_bundle_access')
catalog=source('community_saas_modules')
registered=source('saas_registered_site')
titles=keys(bundles,'TITLES')
modules=keys(catalog,'MODULES')
if index.read_bytes()!=before:raise SystemExit(49)
if titles is None or modules is None:raise SystemExit(50)
flags=['bid' in titles,'bid' in modules,'registry' in catalog,'SKU' in registered,'mapping' in source('pr122_customer_http')]
raise SystemExit(60+sum(1<<i for i,x in enumerate(flags) if x))
PY
