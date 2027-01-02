#!/bin/bash
set -euo pipefail
umask 077
# Read-only companion to private_apply.py. No imports from the running service,
# database queries, user files, credentials, process environment or config reads.
# The existing Shanghai executor reports only the numeric operation exit code.
# 64..127 = known active deployment and checked application sources, plus flags:
# 1 rollback materials, 2 native renewal, 4 enterprise identity and self-service,
# 8 Pro state, 16 workspace sources, 32 service pack checkout source hooks.
# Source hooks are not proof of a bound provider, an enabled profile or billing.
/usr/bin/python3 -IB - <<'PY'
import hashlib, json, re, stat, subprocess
from pathlib import Path

app = Path('/usr/local/lib/xuanjun-customer-center')
release = '26b78a8176b43efa927d82e25136e493188b226465b4a7dec7f3c53ad6efc341'
active = 'abd1e7ab0cf3b7c94b280426744d6b6350d062ee326c5031c10761a6fef12d6d'
previous = 'bd56dc4146d4edd27cf56f447c7a3c3c01711a41d695f66eee722e11daccdb38'
state = Path('/var/lib/xj-cloud-release-intake/center-account-8-1219') / ('admin-' + release)
bundle = Path('/srv/xj-shanghai-publish/registered-incoming') / ('ops-' + release + '.zip')
manifest = 'CUSTOMER_MANIFEST.json'

def read(path):
    st = path.lstat()
    if (path.resolve() != path or not stat.S_ISREG(st.st_mode)
            or st.st_mode & 2 or st.st_size > 8 * 1024 * 1024):
        raise ValueError()
    return path.read_bytes()

def sha(data):
    return hashlib.sha256(data).hexdigest()

def check_snapshot(index):
    plan = json.loads(read(state / 'plan'))
    before, after = plan['before'], plan['after']
    if (plan['pin'] != release or before.get(manifest) != previous
            or after.get(manifest) != active or before.keys() != after.keys()
            or len(before) < 2 or len(before) > 512):
        return False
    # The plan's JSON keys are sorted. Restore slots are numeric, not key order.
    expected = sorted(x for x in before.values() if x is not None)
    saved = sorted(sha(read(p)) for p in state.glob('before-*')
                   if re.fullmatch(r'before-[0-9]+', p.name))
    if expected != saved or sha(read(bundle)) != release:
        return False
    for name, digest in after.items():
        if name == manifest:
            continue
        if not re.fullmatch(r'scripts/[A-Za-z0-9_]+\.py|deploy/pr122-customer-center/ui/management/(?:app\.js|app\.css|index\.html)', name):
            return False
        if digest is None:
            if name in index or (app / name).exists():
                return False
        elif index[name]['sha256'] != digest or sha(read(app / name)) != digest:
            return False
    return True

def main():
    def running():
        return subprocess.run(['/usr/bin/systemctl','is-active','--quiet',
                               'xuanjun-customer-center.service'],timeout=5,
                              stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode == 0
    if not running():
        return 11
    if (state / 'pending').exists():
        return 12
    raw = read(app / manifest)
    if sha(raw) == previous:
        return 13
    if sha(raw) != active:
        return 14
    rows = json.loads(raw)['files']
    index = {row['path']:row for row in rows}
    if len(rows) != len(index):
        return 15
    def source(name):
        path = 'scripts/' + name + '.py'
        if path not in index:
            if (app / path).exists():
                raise ValueError()
            return ''
        data = read(app / path)
        if sha(data) != index[path]['sha256'] or len(data) != index[path]['size']:
            raise ValueError()
        return data.decode('utf-8')
    http, core = source('pr122_customer_http'), source('pr122_customer_core')
    if not http or not core:
        return 16
    flags = 0
    try:
        if check_snapshot(index):
            flags |= 1
    except (OSError,ValueError,KeyError,TypeError):
        pass
    if 'session_resume' in http and 'native-v1' in http and 'def resume_native(' in core:
        flags |= 2
    if 'api/enterprise_identity' in http:
        accounts = source('enterprise_accounts')
        if 'def center_identity(' in accounts and 'enterprise_create_self_status' in accounts:
            flags |= 4
    if 'personal_pro' in http and 'pro_source' in http and source('pro_account'):
        flags |= 8
    if 'self.workspace_sources' in http and 'app.workspace_sources' in http:
        flags |= 16
    if 'pack_source' in http and source('pack_checkout'):
        flags |= 32
    if not running() or (state / 'pending').exists() or read(app / manifest) != raw:
        return 17
    print(json.dumps(dict(release=release,manifest=active,previous=previous,
                          rollback_inputs=bool(flags & 1),source_flags=flags & 62)))
    return 64 + flags

try:
    raise SystemExit(main())
except Exception:
    raise SystemExit(18) from None
PY
