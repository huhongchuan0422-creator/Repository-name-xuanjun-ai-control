#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from json import loads
from base64 import b64decode
root=Path('/usr/local/lib/xuanjun-customer-center')
rows={row['path']:row['sha256'] for row in loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
path='deploy/pr122-customer-center/ui/management/app.js'
script=(root/path).read_bytes()
if sha256(script).hexdigest()!=rows.get(path): raise SystemExit(111)
prefix=b'/*modules*/'
suffix=b'/*endModules*/'
assert script.count(prefix)==script.count(suffix)==1
head,_,rest=script.partition(prefix)
raw,_,tail=rest.partition(suffix)
old=loads(raw)
public=loads(b64decode('W3sia2V5IjoiY29weXJpZ2h0IiwibmFtZSI6Iui9r+iRl+eUs+ivtyIsImRlc2NyaXB0aW9uIjoi6L2v6JGX55Sz6K+35Yqe55CG5pyN5Yqh6LS577yM5a6Y6LS55Y+m6K6h44CCIiwic3VnZ2VzdGVkQ255IjpudWxsLCJiaWxsaW5nTW9kZSI6InVzYWdlIiwidW5pdCI6IuWFgy/ku7YiLCJjYXRlZ29yeSI6IuWujOaVtOezu+e7nyIsInJlZnMiOiJFTlQtRlgtMDEifSx7ImtleSI6InRyYWRlbWFyayIsIm5hbWUiOiLllYbmoIfnlLPor7ciLCJkZXNjcmlwdGlvbiI6IuWVhuagh+eUs+ivt+WKnueQhuacjeWKoei0ue+8jOWumOi0ueWPpuiuoeOAgiIsInN1Z2dlc3RlZENueSI6bnVsbCwiYmlsbGluZ01vZGUiOiJ1c2FnZSIsInVuaXQiOiLlhYMv5Lu2IiwiY2F0ZWdvcnkiOiLlrozmlbTns7vnu58iLCJyZWZzIjoiRU5ULUZYLTAxIn1d'))
keys={row['key'] for row in old}
assert 'community-merchant' in keys
required={row['key'] for row in public}
if required <= keys: raise SystemExit(120)
assert not required & keys
assert all(row['billingMode']=='usage' and row['suggestedCny'] is None for row in public)
at=raw.rindex(b']')
insert=b','+b64decode('W3sia2V5IjoiY29weXJpZ2h0IiwibmFtZSI6Iui9r+iRl+eUs+ivtyIsImRlc2NyaXB0aW9uIjoi6L2v6JGX55Sz6K+35Yqe55CG5pyN5Yqh6LS577yM5a6Y6LS55Y+m6K6h44CCIiwic3VnZ2VzdGVkQ255IjpudWxsLCJiaWxsaW5nTW9kZSI6InVzYWdlIiwidW5pdCI6IuWFgy/ku7YiLCJjYXRlZ29yeSI6IuWujOaVtOezu+e7nyIsInJlZnMiOiJFTlQtRlgtMDEifSx7ImtleSI6InRyYWRlbWFyayIsIm5hbWUiOiLllYbmoIfnlLPor7ciLCJkZXNjcmlwdGlvbiI6IuWVhuagh+eUs+ivt+WKnueQhuacjeWKoei0ue+8jOWumOi0ueWPpuiuoeOAgiIsInN1Z2dlc3RlZENueSI6bnVsbCwiYmlsbGluZ01vZGUiOiJ1c2FnZSIsInVuaXQiOiLlhYMv5Lu2IiwiY2F0ZWdvcnkiOiLlrozmlbTns7vnu58iLCJyZWZzIjoiRU5ULUZYLTAxIn1d')[1:-1]
candidate=head+prefix+raw[:at]+insert+raw[at:]+suffix+tail
assert loads(raw[:at]+insert+raw[at:])==old+public
offset=len(head)+len(prefix)+at
assert candidate[:offset]+candidate[offset+len(insert):]==script
PY
