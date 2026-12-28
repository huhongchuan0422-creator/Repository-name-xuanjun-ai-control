#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,io,json,hashlib,os,pwd,re,stat,tempfile,zipfile
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
name='scripts/stored_service_payment.py'
src=root/name
dest=Path('/srv/xj-shanghai-publish/cloud-exports')
def require(ok,n):
 if not ok:raise SystemExit(n)
rows=json.loads(manifest.read_bytes())['files']
bits=[src.exists(),src.is_file(),src.is_symlink(),any(r.get('path')==name for r in rows),any(str(r.get('path','')).endswith('/stored_service_payment.py') for r in rows),dest.is_dir(),Path('/var/tmp/xj-admin-source-162-1228.json').exists()]
raise SystemExit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
