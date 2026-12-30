#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile
from io import BytesIO
import os,stat,sys,json
app=Path('/usr/local/lib/xuanjun-customer-center')
inbox=Path('/srv/xj-shanghai-publish/registered-incoming')
def load(name,pin):
 p=inbox/(name+pin+('.zip' if name=='owner-service-' else '.json'))
 if p.resolve(strict=True)!=p or not stat.S_ISREG(p.lstat().st_mode):raise SystemExit(70)
 data=p.read_bytes()
 if sha256(data).hexdigest()!=pin:raise SystemExit(71)
 return data
choice=load('owner-choice-','f942c08a88f5982db688c9a1b683b5a3f4f7301053266313c45758746566f624')
body=load('owner-service-','9691094aeef4ebf9998b683c25e8a619cb6d68c8ec8b65dd3502e8b93e3c9490')
if sha256((app/'CUSTOMER_MANIFEST.json').read_bytes()).hexdigest()!='abd1e7ab0cf3b7c94b280426744d6b6350d062ee326c5031c10761a6fef12d6d':raise SystemExit(72)
import pwd,tempfile
user=pwd.getpwnam('xuanjun-customer')
os.initgroups(user.pw_name,user.pw_gid)
os.setgid(user.pw_gid)
os.setuid(user.pw_uid)
with tempfile.TemporaryDirectory() as tmp:
 root=Path(tmp)
 with ZipFile(BytesIO(ZipFile(BytesIO(body)).read('supervisor-bundle.zip'))) as z:
  for name in z.namelist():
   if Path(name).name!=name:raise SystemExit(73)
   (root/name).write_bytes(z.read(name))
 sys.path[:0]=[tmp,str(root/'supervisor.zip'),str(app)]
 import owner_live_reader as reader
 import personal_management_entry as entry
 with reader.open_center_readonly() as c:
  try: selected=reader.select_owner(c,read_choice=lambda:choice)
  except PermissionError:raise SystemExit(74)
  read=entry.owner_permit_reader(c,account=selected.account,revision=selected.revision,read_choice=selected.read_choice)
  if not read()['active']:raise SystemExit(75)
 print('OWNER_PROJECT_CURRENT')
PY
