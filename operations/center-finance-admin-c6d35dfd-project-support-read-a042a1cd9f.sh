#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,json,sys
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock')
active='c6d35dfdbcf126177d732c8af0f7e33542213224f68f9340f40280e646d6fffd'
expected={
 'deploy/pr122-customer-center/ui/management/app.js':'bd1f94fd4c2e087bbb406a03ba672b47d0f9e71375fffcb48061a35fb6d0684f',
 'scripts/support_ops.py':'650efa7aba35535009a902690ce14670163bfa45c2622f3d16e9261086751638',
 'scripts/area_service.py':'f8b09a1e18e14b80ab0573efbc38ddda8f6ada0f7be7dda0e8c76ffba91a045a',
}
def read(path):
 if path.resolve(strict=True)!=path or not path.is_file() or path.stat().st_mode&2:
  raise SystemExit(160)
 if not 0<path.stat().st_size<=8*1024*1024:
  raise SystemExit(160)
 return path.read_bytes()
if lock.resolve(strict=True)!=lock or not lock.is_file():sys.exit(161)
with lock.open('rb') as run_lock:
 fcntl.flock(run_lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
 directory=state/('admin-'+active)
 if (directory/'pending').exists():sys.exit(162)
 plan=json.loads(read(directory/'plan'))
 if plan['pin']!=active:sys.exit(162)
 rows=json.loads(read(root/'CUSTOMER_MANIFEST.json'))['files']
 if len({row['path'] for row in rows})!=len(rows):sys.exit(163)
 manifest={row['path']:row for row in rows}
 issues=0
 for i,(name,want) in enumerate(expected.items()):
  data=read(root/name)
  actual=hashlib.sha256(data).hexdigest()
  record=manifest.get(name,{})
  if record.get('sha256')!=actual or record.get('size')!=len(data):
   sys.exit(164+i)
  if i<2 and plan['after'].get(name)!=actual:
   sys.exit(167+i)
  same=actual==want
  if not same:issues|=1<<i
  print('CENTER_PROJECT_SUPPORT_HASH',i,actual,len(data),'MATCH' if same else 'MISMATCH')
 if issues:sys.exit(170+issues)
 print('CENTER_PROJECT_SUPPORT_FRONTIER_OK')
PY
