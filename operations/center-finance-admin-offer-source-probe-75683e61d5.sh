#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,pathlib
root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
name='scripts/enterprise_offer.py'
p=root/name
m=root/'CUSTOMER_MANIFEST.json'
if any(x.resolve()!=x or not x.is_file() for x in (p,m)):
    raise SystemExit(139)
original=m.read_bytes()
raw=p.read_bytes()
digest=hashlib.sha256(raw).hexdigest()
rows=[r for r in json.loads(original)['files'] if r.get('path')==name]
if len(rows)!=1 or (rows[0]['sha256'],rows[0]['size'])!=(digest,len(raw)) or original!=m.read_bytes():
    raise SystemExit(139)
known=["74e62a60f5976ef76bbe22f33170aba7cef200fad7ec8ee0dda962d089e5ee5c","e511bad48ffeb77cb954ba26b8fab6ac2958c25af0c77bef828b45e4c4788c10","f952b8dddc9234e6f55bd888866e6fe7808da87e1a35066b42e2f136beb4972a"]
raise SystemExit(130+known.index(digest) if digest in known else 138)
PY
