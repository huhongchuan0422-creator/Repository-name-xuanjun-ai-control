#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import os,fcntl,stat,json,tempfile,subprocess,zipfile
from hashlib import sha256
name='saas-1226/speech-integration/host/office-bound.mjs'
root=Path('/opt/xj-office-speech-ab7aea5a')
target=root/name
staging=Path('/srv/xj-shanghai-publish/registered-incoming')
proof=Path('/var/lib/xj-cloud-release-intake/saas-office-code-ab7aea5a')
def artifact(digest):
    package=staging/f'ops-{digest}.zip'
    assert sha256(package.read_bytes()).hexdigest()==digest
    with zipfile.ZipFile(package) as z:
        manifest=json.loads(z.read('manifest.json'))
        data=z.read(name)
        assert sha256(data).hexdigest()==manifest[name]
        return data
old=artifact('ab7aea5aee440989a2a586a8a5927fa99950343fbc1171e705a6e8409683555d')
new=artifact('d5b69651745801c3895d93d4d3f1e821b7c4f0d7ca9604a42ad0c93c070071ac')
before=b"if(task.status==='queued')await host.runOne(req)"
after=b"if(task.status==='queued'||task.status==='running')await host.runOne(req)"
assert old.count(before)==1 and old.replace(before,after)==new
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert target.resolve()==target and target.is_file()
assert target.read_bytes()==old
backup=proof/'office-bound-before-resume.mjs'
if backup.exists():
    assert backup.resolve()==backup and backup.read_bytes()==old
else:
    with backup.open('xb') as f:
        f.write(old)
        f.flush()
        os.fsync(f.fileno())
service='xuanjun-customer-center.service'
def active():
    subprocess.run(['/usr/bin/systemctl','is-active','--quiet',service],check=True,timeout=10)
    assert Path('/run/xuanjun-customer-api/office.sock').is_socket()
def put(payload):
    st=target.stat()
    with tempfile.NamedTemporaryFile(dir=target.parent,delete=False) as f:
        os.fchown(f.fileno(),st.st_uid,st.st_gid)
        os.fchmod(f.fileno(),stat.S_IMODE(st.st_mode))
        f.write(payload);f.flush();os.fsync(f.fileno())
    os.replace(f.name,target)
active()
with tempfile.NamedTemporaryFile(suffix='.mjs') as f:
    f.write(new);f.flush()
    subprocess.run(['node','--check',f.name],check=True,capture_output=True,timeout=10)
try:
    put(new)
    assert target.read_bytes()==new
    active()
except BaseException:
    if target.read_bytes()==new:put(old)
    raise
PY
