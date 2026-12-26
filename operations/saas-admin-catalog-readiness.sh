#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from json import loads
root=Path('/usr/local/lib/xuanjun-customer-center')
rows={row['path']:row['sha256'] for row in loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
path='deploy/pr122-customer-center/ui/management/app.js'
script=(root/path).read_bytes()
if sha256(script).hexdigest()!=rows.get(path): raise SystemExit(111)
try:
    definitions=loads(script.split(b'/*modules*/',1)[1].split(b'/*endModules*/',1)[0])
    keys={item['key'] for item in definitions}
except (IndexError,ValueError,KeyError): raise SystemExit(112)
required=('copyright','trademark','community-merchant')
missing=sum((1<<index) for index,key in enumerate(required) if key not in keys)
raise SystemExit(130+missing if missing else 0)
PY
