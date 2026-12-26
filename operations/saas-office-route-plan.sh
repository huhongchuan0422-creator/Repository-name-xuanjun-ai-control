#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
release=Path('/var/lib/xj-cloud-release-intake/saas-office-code-ab7aea5a')
runtime=Path('/opt/xj-office-speech-ab7aea5a/saas-1226/speech-integration/host')
app=Path('/usr/local/lib/xuanjun-customer-center')
nginx=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
service=Path('/etc/systemd/system/xuanjun-customer-center.service.d/75-saas-office-speech.conf')
dest=release/'runtime-plan'
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
def sha(data):return hashlib.sha256(data).hexdigest()
checks=json.loads((release/'digests.json').read_bytes())
for name,expected in checks['before'].items():
    if sha((app/name).read_bytes())!=expected:raise SystemExit(131)
if service.exists() or service.is_symlink():raise SystemExit(132)
node=shutil.which('node')
assert node and re.fullmatch(r'/[\w./-]+',node)
assert subprocess.run([node,'-e','require("node:sqlite")'],capture_output=True).returncode==0
assert subprocess.run(['/usr/sbin/runuser','-u','xuanjun-customer','--','test','-r',str(runtime/'worker.mjs')]).returncode==0
before=nginx.read_bytes()
route=(runtime/'office-routes.conf').read_bytes()
assert route.startswith(b'# Follow the existing customer API')
assert route.count(b'location ^~ /customer/center/api/office-speech/')==1
if b'/customer/center/api/office-speech/' in before:raise SystemExit(133)
locations=list(re.finditer(rb'(?m)^([ \t]*)server_name[ \t]+[^;\n]*\bxuanjunai[.]xin\b[^;\n]*;[^\n]*\n',before))
if len(locations)!=1:raise SystemExit(134)
match=locations[0]
changed=before[:match.end()]+b'\n'+b''.join(match.group(1)+line+b'\n' for line in route.splitlines())+before[match.end():]
assert changed.replace(b'\n'+b''.join(match.group(1)+line+b'\n' for line in route.splitlines()),b'',1)==before
assert subprocess.run(['/usr/sbin/nginx','-t'],capture_output=True).returncode==0
environment=f'[Service]\nEnvironment=XJ_OFFICE_NODE={node}\nEnvironment=XJ_OFFICE_PYTHON=/usr/bin/python3\nEnvironment=XJ_OFFICE_HOME={runtime}\nEnvironment=XJ_OFFICE_DATA=/var/lib/xuanjun-saas-office\n'.encode()
files={'nginx-before':before,'nginx-after':changed,'service-after':environment}
state={key:sha(raw) for key,raw in files.items()}
files['sha.json']=json.dumps(state,sort_keys=True).encode()
if dest.exists():
    assert all((dest/key).read_bytes()==raw for key,raw in files.items())
else:
    with tempfile.TemporaryDirectory(dir=release,prefix='.route-plan-') as scratch:
        staged=Path(scratch)/'plan'
        staged.mkdir(mode=0o700)
        for key,raw in files.items():(staged/key).write_bytes(raw)
        os.rename(staged,dest)
PY
