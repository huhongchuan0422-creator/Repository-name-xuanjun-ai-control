#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from json import loads
import pwd,grp,subprocess
app=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/saas-office-code-ab7aea5a')
def sha(path):return sha256(path.read_bytes()).hexdigest()
proof=loads((state/'digests.json').read_bytes())
rows={row['path']:row['sha256'] for row in loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
assert len(proof['before'])==4 and len(proof['after'])==6
for name,h in proof['before'].items():
    assert sha(state/'before'/name)==h
for name,h in proof['after'].items():
    assert sha(state/'after'/name)==h
    if name!='CUSTOMER_MANIFEST.json':
        assert sha(app/name)==rows[name]==h
route=state/'runtime-plan'
routes=loads((route/'sha.json').read_bytes())
for name,expected in routes.items():assert sha(route/name)==expected
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert conf.read_bytes().count(b'location ^~ /customer/center/api/office-speech/')==1
assert sha(Path('/etc/systemd/system/xuanjun-customer-center.service.d/75-saas-office-speech.conf'))==routes['service-after']
owner=pwd.getpwnam('xuanjun-customer').pw_uid
data=Path('/var/lib/xuanjun-saas-office')
assert data.resolve()==data and data.stat().st_uid==owner and data.stat().st_mode&0o077==0
sock=Path('/run/xuanjun-customer-api/office.sock')
assert sock.is_socket() and sock.stat().st_gid==grp.getgrnam('nginx').gr_gid and sock.stat().st_mode&0o007==0
subprocess.run(['/usr/bin/systemctl','is-active','--quiet','xuanjun-customer-center.service','nginx'],check=True)
PY
