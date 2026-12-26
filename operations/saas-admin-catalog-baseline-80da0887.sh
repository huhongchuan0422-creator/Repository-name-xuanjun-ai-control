#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from json import loads, dumps
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest=loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
rows={row['path']:row['sha256'] for row in manifest['files']}
out={}
for name in ('app.js','app.css','index.html'):
    path='deploy/pr122-customer-center/ui/management/'+name
    digest=sha256((root/path).read_bytes()).hexdigest()
    out[name]={'sha256':digest,'matchesManifest':digest==rows.get(path)}
print(dumps(out,sort_keys=True))
PY
