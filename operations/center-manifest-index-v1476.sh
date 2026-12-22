#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,json,hashlib,stat,pwd,re
from pathlib import Path
p=Path('/usr/local/lib/xuanjun-customer-center/CUSTOMER_MANIFEST.json')
assert p.resolve()==p and p.is_file() and p.stat().st_size<4000000
b=p.read_bytes()
rows=json.loads(b)['files']
d={'sha256':hashlib.sha256(b).hexdigest(),'files':[],'excluded':0}
seen=set()
for r in rows:
 n=r['path']
 if not re.fullmatch(r'[A-Za-z0-9_./@+-]{1,240}',n) or Path(n).is_absolute() or '..' in Path(n).parts or re.search(r'(?i)(^|/)(\.env|credentials?|secrets?|private[-_]keys?)(/|\.|$)|\.(key|pem|pfx|sqlite|db)$',n):
  d['excluded']+=1;continue
 assert n not in seen and type(r['size'])==int and r['size']>=0 and re.fullmatch('[a-f0-9]{64}',r['sha256'])
 seen.add(n)
 d['files'].append(dict(path=n,size=r['size'],sha256=r['sha256']))
assert b==p.read_bytes()
fd=os.open('/tmp/xj-sh-capacity-centermf1476-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
