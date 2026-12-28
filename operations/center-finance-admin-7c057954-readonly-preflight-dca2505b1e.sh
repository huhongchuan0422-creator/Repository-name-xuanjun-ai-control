#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib, io, json, os, re, shutil, stat, subprocess, sys, tempfile, time, zipfile
from contextlib import contextmanager, closing
from pathlib import Path as P
APP = P('/usr/local/lib/xuanjun-customer-center')
INBOX = P('/srv/xj-shanghai-publish/registered-incoming')
MAN = 'CUSTOMER_MANIFEST.json'
UI = 'deploy/pr122-customer-center/ui/management/'
WEB = ('app.js', 'app.css', 'index.html')
LIMIT = 8 * 1024 * 1024

def need(ok, code):
    if not ok:
        raise SystemExit(code)

@contextmanager
def stage(code, names=()):
    try:
        yield
    except Exception as exc:
        for i, name in enumerate(names, 1):
            if name == getattr(exc, 'filename', None) or name in str(exc):
                raise SystemExit(20 + i if code == 92 and i >= 10 else code + i) from None
        raise SystemExit(code) from None

def sha(b):
    return hashlib.sha256(b).hexdigest() if b is not None else None

def encode(d):
    return json.dumps(d, ensure_ascii=False, sort_keys=True, separators=(',', ':')).encode()

def safe(p):
    need(p.resolve() == p and p.is_file() and (not p.stat().st_mode & 2), 51)
    return p.read_bytes()

def bundle(pin):
    p = INBOX / ('ops-' + pin + '.zip')
    with stage(83):
        need(p.exists(), 120)
        need(p.stat().st_size <= LIMIT, 52)
        raw = safe(p)
    need(sha(raw) == pin, 53)
    names = {k + ext for k in ('frontend', 'backend') for ext in ('.py', '.json')}
    with stage(84), zipfile.ZipFile(io.BytesIO(raw)) as z:
        entries = z.infolist()
        need(not z.comment and len(entries) == 5 and (set(z.namelist()) == names | {'manifest.json'}) and (sum((e.file_size for e in entries)) <= LIMIT) and all((e.filename == e.orig_filename and stat.S_ISREG(e.external_attr >> 16) and (e.compress_type == 8) and (not (e.flag_bits or e.extra or e.comment)) for e in entries)), 54)
        parts = {k: z.read(k) for k in names}
        files = {k: dict(sha256=sha(v), size=len(v)) for k, v in parts.items()}
        need(z.read('manifest.json') == encode(dict(format='xj-admin-upgrade-v1', files=files)), 55)

    def load(k):
        with stage(85 if k == 'backend' else 86):
            ns = {'__name__': k, 'switch_guard_version': 1}
            exec(compile(parts[k + '.py'], k, 'exec'), ns)
            return (ns, json.loads(parts[k + '.json']))
    return (load('backend'), load('frontend'))

def probe(frontend_only=False):
    pin = '7c0579540dfa4a3f94489ebd2a8f1d57ad7ee9cdcb3b181c45a145536670b0a2'
    (backend, config), (frontend, changes) = bundle(pin)
    manifest = json.loads(safe(APP / MAN))
    rows = {row['path']: row for row in manifest['files']}
    need(len(rows) == len(manifest['files']), 61)
    smtp = 'scripts/community_mail_delivery.py'
    smtp_expected = '226597333cde5d3493c1c985bf7aab7787511515559359236af9ef4ddf723910'
    need(rows.get(smtp, {}).get('sha256') == smtp_expected and sha(safe(APP / smtp)) == smtp_expected, 69)
    before = {}
    scripts = [] if frontend_only else backend['REQUIRED'] + backend['OPTIONAL']
    for name in (*scripts, *(UI + n for n in WEB)):
        path = APP / name
        need(path.resolve() == path, 60)
        if not path.exists():
            need(name not in rows and name in backend['OPTIONAL'], 62)
            continue
        data = safe(path)
        row = rows.get(name)
        need(row and (row['sha256'], row['size']) == (sha(data), len(data)), 63)
        before[name] = data
    sources = {name: before[name] for name in scripts if name in before}
    authority = 'scripts/community_saas_finance_authority.py'
    if 'sessionGuard' in config and authority in sources:
        need(sources[authority] == config['after'][authority].encode(), 32)
        config['before'][authority] = sha(sources[authority])
    diagnostics = (backend['REQUIRED'][:6] + backend['OPTIONAL'][:4] +
                   backend['REQUIRED'][6:] + backend['OPTIONAL'][4:])
    if not frontend_only:
        with stage(92, diagnostics):
            backend['apply_upgrade'](sources, config)
    print('XJ_MODEL_ADMIN_WEB ' + ' '.join(name+'='+sha(before[UI+name]) for name in WEB), flush=True)
    with stage(102, WEB):
        rendered = frontend['apply_upgrade']({key: before[UI + key] for key in WEB}, changes)
        executable = shutil.which('node')
        need(executable and subprocess.run([executable, '--check'], input=rendered['app.js'],
                                           capture_output=True, timeout=25).returncode == 0, 67)
    print('ADMIN_PREFLIGHT_MATCH', pin)

probe()
PY
