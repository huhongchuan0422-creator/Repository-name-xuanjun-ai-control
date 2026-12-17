#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,importlib.util,json,os,re
from pathlib import Path
b=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-first-five-be9b5c17'
target=b/'releases'/name
source=Path('/usr/local/libexec/pr122_website_release.py')
assert hashlib.sha256(source.read_bytes()).hexdigest()=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895'
j=json.loads((b/'transactions'/(name+'.json')).read_bytes())
spec=importlib.util.spec_from_file_location('publisher',source);p=importlib.util.module_from_spec(spec);spec.loader.exec_module(p)
def code(e):
    if e is None: return 'NONE'
    if not isinstance(e,str): return 'OTHER'
    c=e.split(':',1)[0]
    return c if re.fullmatch(r'(?:RELEASE_ENVELOPE|CSP|PREPARED_RELEASE|TREE|MANIFEST|FILE|UNEXPECTED|MISSING|OVERALL_DEADLINE|SIZE|SHA256|PATH|UNSAFE|WRONG)_[A-Z0-9_]+',c) else 'OTHER'
out={'historical':code(j.get('target_envelope_failure')), 'current_envelope':'OK','current_tree':'OK','prior_active':(b/'current').resolve().name=='pr122-website-domain-brand-20261212-01'}
with p.Deadline(45) as d:
    for key,fn in [('current_envelope',lambda:p.verify_release_envelope(b,target,j,0,d)),('current_tree',lambda:p.verify_tree(target/'public',j['trusted_manifest'],d,0))]:
        try: fn()
        except p.Hold as e: out[key]=code(str(e))
        except OSError: out[key]='OS_ERROR'
fd=os.open('/tmp/pr122-first-five-envelope-result.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as f:
    os.fchmod(f.fileno(),0o644);json.dump(out,f,sort_keys=True)
PY
