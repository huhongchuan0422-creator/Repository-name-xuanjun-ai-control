#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,io,json,pathlib,tokenize
root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
name='scripts/enterprise_services.py'
path=root/name
manifest=root/'CUSTOMER_MANIFEST.json'
if any(p.resolve()!=p or not p.is_file() for p in (path,manifest)):raise SystemExit(159)
if path.stat().st_size>1048576:raise SystemExit(159)
start=manifest.read_bytes()
data=path.read_bytes()
rows=[r for r in json.loads(start)['files'] if r.get('path')==name]
if len(rows)!=1 or (rows[0]['sha256'],rows[0]['size'])!=(hashlib.sha256(data).hexdigest(),len(data)) or start!=manifest.read_bytes():
    raise SystemExit(159)
normalized=data.decode('utf-8-sig').replace('\r\n','\n')
if hashlib.sha256(normalized.encode()).hexdigest()=='f858e74f98675361f73ba9dd2cfc7810c1d41475f5a944b00f0ea373fcc28d53':raise SystemExit(150)
items=[(t.type,t.string) for t in tokenize.generate_tokens(io.StringIO(normalized).readline)
       if t.type not in (tokenize.COMMENT,tokenize.NL)]
raise SystemExit(151 if hashlib.sha256(json.dumps(items,ensure_ascii=True).encode()).hexdigest()=='5d7c15536bc788d96c536277394a5e0e907462460ffb898721ec749a74c0ec11' else 152)
PY
