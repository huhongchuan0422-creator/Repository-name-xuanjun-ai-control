#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import io,json,hashlib,os,pwd,re,stat,tempfile,zipfile
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
name='deploy/pr122-customer-center/ui/management/app.js'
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
# Limit export to the exact last-activated, registered frontend file.
release=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219/admin-8f2d33b0ddec71ed4d6bba98b3477a94b27e8003be5e04cf18179dfdeceee562')
plan=release/'plan'
require(plan.resolve(strict=True)==plan and plan.stat().st_uid==0 and plan.is_file()
        and not (release/'pending').exists(),48)
receipt=json.loads(plan.read_bytes())
require(receipt['pin']==release.name[6:] and receipt['after'][name]==sha(data),49)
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
meta=Path('/var/tmp/xj-admin-source-delivery-locator-8f2d.json')
with meta.open('xb') as f:
 os.fchown(f.fileno(),0,gid);os.fchmod(f.fileno(),0o640);f.write(json.dumps(info).encode())
PY

