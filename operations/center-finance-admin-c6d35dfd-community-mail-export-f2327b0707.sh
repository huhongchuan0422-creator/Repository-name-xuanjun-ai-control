#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,io,json,hashlib,os,pwd,re,stat,tempfile,zipfile
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
name='scripts/community_mail_delivery.py'
src=root/name
dest=Path('/srv/xj-shanghai-publish/cloud-exports')
def require(ok,n):
 if not ok:raise SystemExit(n)
for p in (manifest,src):
 require(p.resolve(strict=True)==p and p.is_file() and p.stat().st_size<4000000,41)
baseline=manifest.read_bytes()
rows=[r for r in json.loads(baseline)['files'] if r['path']==name]
data=src.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
require(len(rows)==1 and rows[0]['sha256']==sha(data) and rows[0]['size']==len(data),42)
require(not re.search(rb'BEGIN [A-Z ]*PRIVATE KEY|Bearer [A-Za-z0-9_.-]{12,}|gh[pousr]_|AKIA[A-Z0-9]{16}|sk-[a-zA-Z0-9]{24,}|[A-Za-z0-9._+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',data),43)
for node in ast.walk(ast.parse(data)):
 if isinstance(node,ast.Assign) and isinstance(node.value,ast.Constant) and isinstance(node.value.value,(str,bytes)) and node.value.value:
  require(not any(isinstance(t,ast.Name) and re.search(r'(password|private_key|token|secret|api_key)$',t.id,re.I) for t in node.targets),44)
active='c6d35dfdbcf126177d732c8af0f7e33542213224f68f9340f40280e646d6fffd'
release=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219/admin-'+active)
plan=release/'plan'
require(plan.resolve(strict=True)==plan and plan.stat().st_uid==0 and plan.is_file()
        and not (release/'pending').exists(),48)
receipt=json.loads(plan.read_bytes())
app='deploy/pr122-customer-center/ui/management/app.js'
require(receipt['pin']==active and receipt['after'][app]==sha((root/app).read_bytes()),49)
require(src.read_bytes()==data and manifest.read_bytes()==baseline,45)
require(dest.resolve(strict=True)==dest and dest.is_dir() and dest.stat().st_uid==0 and not dest.stat().st_mode&0o022,46)
buf=io.BytesIO()
with zipfile.ZipFile(buf,'w') as z:z.writestr(zipfile.ZipInfo(name),data,zipfile.ZIP_DEFLATED)
blob=buf.getvalue()
p=dest/(sha(blob)+'.zip')
gid=pwd.getpwuid(988).pw_gid
if not p.exists():
 with p.open('xb') as f:
  os.fchown(f.fileno(),0,gid);os.fchmod(f.fileno(),0o640);f.write(blob);f.flush();os.fsync(f.fileno())
require(p.resolve()==p and p.stat().st_uid==0 and p.read_bytes()==blob,47)
info=dict(archive=sha(blob),source=sha(data),size=len(data))
meta=Path('/var/tmp/xj-admin-source-community-mail-c6d35dfd.json')
with meta.open('xb') as f:
 os.fchown(f.fileno(),0,gid);os.fchmod(f.fileno(),0o640);f.write(json.dumps(info).encode())
PY

