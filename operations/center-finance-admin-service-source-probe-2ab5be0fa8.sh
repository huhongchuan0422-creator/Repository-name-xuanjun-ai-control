#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,pathlib
root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
name='scripts/enterprise_services.py'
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
known=["f858e74f98675361f73ba9dd2cfc7810c1d41475f5a944b00f0ea373fcc28d53","c9486dfb12d867079531e9b36f96d27ab4849b7b79169d3ef25c88c4806e4448","5c3b46791328c458da0027a3a606f0f93ba05be6fe631f6e0576e29022fead5d","d9fe69f9ce1cf9b062b9dd1319981da282c63753fdaff016a4b24be502a8f1cd","741bb1bb300fead60531086efdd09e13e57826a08a18f60a24671ef45549e9eb","95cd57f6ecd7677a828edd0b5348491ddc56f7eead191fbaa223bc94d77832b2","240007c027703256b6586fc424792365ae7f6edffc69aa6da0e422ca2b3dba5e","30928914b4b9bcfb1095d5ba631473456fb32639865c3cf813415526a83c769f"]
raise SystemExit(130+known.index(digest) if digest in known else 138)
PY
