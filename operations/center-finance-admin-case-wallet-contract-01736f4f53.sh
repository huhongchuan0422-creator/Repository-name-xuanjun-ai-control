#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast, hashlib, json
from pathlib import Path
root = Path('/usr/local/lib/xuanjun-customer-center')
manifest = json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
rows = {row['path']: row for row in manifest['files']}
checks = (
    ('scripts/enterprise_case_provider.py', {'scoped', 'case_available'}),
    ('scripts/center_stored.py', {'wechat_topup_history', 'first_enterprise_topup'}),
)
mask = 0
for index, (name, symbols) in enumerate(checks):
    path = root/name
    if path.resolve() != path or not path.is_file():
        continue
    data = path.read_bytes()
    mask |= 1 << (index * 3)
    row = rows.get(name, {})
    if row.get('sha256') == hashlib.sha256(data).hexdigest() and row.get('size') == len(data):
        mask |= 2 << (index * 3)
    available = {node.name for node in ast.parse(data).body if isinstance(node, ast.FunctionDef)}
    if symbols <= available:
        mask |= 4 << (index * 3)
raise SystemExit(120 + mask)
PY
