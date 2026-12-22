#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import json,re,hashlib,os,pwd,stat
from pathlib import Path
root=Path('/etc/xj-shanghai-registered-publish')
assert root.resolve()==root and root.is_dir()
d=dict(scanned=0,invalid=0,unit_matches=0,digest_matches=0,refs=[])
def walk(x):
 if type(x)==dict:
  for k,v in x.items():yield k;yield from walk(v)
 elif type(x)==list:
  for v in x:yield from walk(v)
 elif type(x)==str:yield x
def hit(v):return bool(re.fullmatch('[0-9a-fA-F]{64}',v)) and hashlib.sha256(v.lower().encode()).hexdigest()=='bb313cfa43956e932be30475bb216fff4038259ac369f38a7812e35f9f013d00'
def unit(v):return bool(re.search(r'(^|/)(xuanjun-)?enterprise-qa($|/|\.service$)',v))
for p in root.rglob('*.json'):
 try:
  assert p.resolve()==p and p.is_file() and p.stat().st_size<5000000 and not p.stat().st_uid and not p.stat().st_mode&0o022
  obj=json.loads(p.read_bytes())
  vals=list(walk(obj))
  d['scanned']+=1
  service=any(map(unit,vals)) or unit(p.stem)
  match=any(map(hit,vals))
  d['unit_matches']+=int(service)
  d['digest_matches']+=int(match)
  if service and match:
   key=obj.get('project',p.stem)
   for rid,r in obj.get('releases',{}).items():
    if any(map(hit,walk(r))) and all(re.fullmatch('[a-z0-9][a-z0-9-]{0,63}',x) for x in (key,rid)):
     d['refs'].append([key,rid])
 except Exception:d['invalid']+=1
fd=os.open('/tmp/xj-sh-capacity-qareg1477-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
