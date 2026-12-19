#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,pathlib,sqlite3,subprocess
service='xuanjun-customer-center.service'
def pid():
 return int(subprocess.check_output(['/usr/bin/systemctl','show',service,'-p','MainPID','--value']))
p=pid()
assert p>1
source=pathlib.Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_identity.py')
assert source.is_file() and source.resolve()==source
raw=source.read_bytes()
assert b'PR122_IDENTITY_AUTHORIZATION_V1' in raw
assert b'task.order.publish' not in raw and b'task.order.receipt' not in raw
assert hashlib.sha256(raw).hexdigest()=='5b2ac934db915193fc6e8930f5b59af43d17bd88ee3fbd5b8393d90f3cdbf6c0'
assert p==pid()
PY
