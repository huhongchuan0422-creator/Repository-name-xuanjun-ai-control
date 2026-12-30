#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib
root=Path('/usr/local/lib/xuanjun-customer-center')
scripts=root/'scripts'
http=scripts/'pr122_customer_http.py'
if not http.is_file():
    raise SystemExit(79)
source=http.read_bytes()
missing=0
if hashlib.sha256(source).hexdigest()!='1d367ad0ffd1a8b68d71d3a004d6e119856d7f6c024b15e0b841c4c05ffd9087':
    missing |= 1
if not all(x in source for x in (b'workspace_sources',b'app.factory()',b'deployment_profile')) or not (scripts/'workspace.py').is_file():
    missing |= 2
if not all((scripts/name).is_file() for name in ('enterprise_accounts.py','enterprise_services.py')):
    missing |= 4
if not any(all((base/name).is_file() for name in ('bid_center.py','bid_provider.py','bid/customer_host.py')) for base in (root,scripts,root/'bid-center')):
    missing |= 8
if not any(b'bid_center' in p.read_bytes() for p in (*root.glob('*.py'),*scripts.glob('*.py')) if not p.is_symlink() and p.stat().st_size<2000000):
    missing |= 16
raise SystemExit(80+missing if missing else 0)
PY
