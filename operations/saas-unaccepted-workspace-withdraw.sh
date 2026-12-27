#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl, hashlib, json, os, stat, subprocess, tempfile, time
app=Path('/usr/local/lib/xuanjun-customer-center')
plan=Path('/var/lib/xj-cloud-release-intake/saas-unaccepted-workspace-withdrawal')
vhost=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
drops=Path('/etc/systemd/system/xuanjun-customer-center.service.d')
service='xuanjun-customer-center.service'
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock, fcntl.LOCK_EX|fcntl.LOCK_NB)
replacements={vhost,*(app/p for p in ('CUSTOMER_MANIFEST.json','scripts/pr122_customer_http.py','scripts/saas_bundle_access.py','deploy/pr122-customer-center/ui/app.js'))}
removed={*(app/'scripts'/f'{p}.py' for p in ('office_center','office_listener','document_ocr_center','voice_order_center','voice_order_draft','voice_order_commit','asset_library_center','asset_library_store','customer_followup_center','customer_followup_store')),
         *(drops/p for p in ('75-saas-office-speech.conf','76-saas-document-ocr.conf','77-saas-asset-library.conf','78-saas-customer-followup.conf'))}
proof=json.loads((plan/'digests.json').read_bytes())
staged={}
for kind, expected in (('before',replacements|removed),('after',replacements)):
    assert set(proof[kind])=={str(p) for p in expected}
    files={}
    for p in expected:
        body=(plan/kind/str(p).lstrip('/')).read_bytes()
        assert hashlib.sha256(body).hexdigest()==proof[kind][str(p)]
        files[p]=body
    staged[kind]=files
before, after=staged['before'],staged['after']
metadata={}
for p, body in before.items():
    assert p.resolve()==p and p.is_file() and p.read_bytes()==body
    metadata[p]=p.stat()
def replace(path, body):
    fd, name=tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd,'wb') as handle:
            info=metadata[path]
            os.fchown(handle.fileno(), info.st_uid, info.st_gid)
            os.fchmod(handle.fileno(),stat.S_IMODE(info.st_mode))
            handle.write(body)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(name,path)
    finally:
        if os.path.exists(name): os.unlink(name)
def cmd(*argv):
    return subprocess.run(argv,check=True,capture_output=True,text=True,timeout=70).stdout.strip()
def reload_proxy():
    cmd('/usr/sbin/nginx','-t')
    cmd('systemctl','reload','nginx')
def restart_center():
    cmd('systemctl','daemon-reload')
    cmd('systemctl','restart',service)
    cmd('systemctl','is-active',service)
def status(path):
    return cmd('curl','--silent','--show-error','--max-time','6','--resolve','xuanjunai.xin:443:127.0.0.1','--output','/dev/null','--write-out','%{http_code}','https://xuanjunai.xin'+path)
def ready():
    for _ in range(20):
        try:
            if status('/customer/center/')=='200': return
        except subprocess.CalledProcessError:
            pass
        time.sleep(.5)
    raise RuntimeError('center not ready')
ready()
assert status('/customer/center/api/me')=='403'
try:
    replace(vhost,after[vhost])
    reload_proxy()
    for p in sorted(replacements-{vhost}): replace(p,after[p])
    for p in sorted(removed): p.unlink()
    restart_center()
    ready()
    assert status('/customer/center/api/me')=='403'
    assert all(p.read_bytes()==body for p,body in after.items())
    assert all(not p.exists() for p in removed)
    print('WITHDRAWAL verified restored=5 detached=14 center=200 anonymous=403')
except BaseException:
    for p,body in before.items():
        if not p.exists() or p.read_bytes()!=body: replace(p,body)
    reload_proxy()
    restart_center()
    ready()
    raise
PY
