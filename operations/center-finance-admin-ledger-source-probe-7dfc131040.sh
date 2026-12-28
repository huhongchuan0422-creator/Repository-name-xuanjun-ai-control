#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,pathlib
root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
name='scripts/enterprise_ledger.py'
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
known=["98a851a7440c7c1c6c4781cccdb574bdd14827ea6e9893f3adbd9c113a66981d","407981461cdf9d1b46fa640fb30f92f27dc7bd601cfffb67ee3ab8ec027fbbd1","86e156095477923dfc293cb5bfa1a3e8cad76b0c58ac6f8669db7fb5d396f56f","114d982dcfd217bfcd007bac3741a9b524ef1aa14339b5f6213623b699815281","3365311d5297634588611d2955dd65602f6eadf05d14c0e5c2d9d1a2b461884e","d956f073305bea790930d8dfe48ed6e95972b587e78601b45e31a88c64c9b797"]
raise SystemExit(130+known.index(digest) if digest in known else 138)
PY
