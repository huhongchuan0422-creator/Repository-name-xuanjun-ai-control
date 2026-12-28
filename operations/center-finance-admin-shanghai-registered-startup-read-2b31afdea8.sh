#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast, hashlib, json
from pathlib import Path
root = Path('/usr/local/lib/xuanjun-customer-center')
manifest = json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
rows = {row['path']: row for row in manifest['files']}
names = ('scripts/pr122_customer_ops.py', 'scripts/pr122_customer_providers.py',
         'scripts/pr122_customer_profile.py', 'scripts/enterprise_listener.py')
mask = 0
for index,name in enumerate(names):
    path = root/name
    if path.resolve()!=path or not path.is_file():
        continue
    raw = path.read_bytes()
    row = rows.get(name, {})
    if hashlib.sha256(raw).hexdigest()!=row.get('sha256') or len(raw)!=row.get('size'):
        raise SystemExit(90+index)
    mask |= 1 << index
    references = {n.id for n in ast.walk(ast.parse(raw)) if isinstance(n,ast.Name)}
    references.update(n.attr for n in ast.walk(ast.parse(raw)) if isinstance(n,ast.Attribute))
    if 'management_key_registration' in references or 'install_management_keys' in references:
        mask |= 1 << (index+4)
raise SystemExit(1+mask if mask<127 else 255)
PY
