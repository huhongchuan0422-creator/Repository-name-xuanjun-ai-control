#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib, io, json, os, re, shutil, stat, subprocess, sys, tempfile, time, zipfile
from contextlib import contextmanager, closing
from pathlib import Path as P
INBOX = P('/srv/xj-shanghai-publish/registered-incoming')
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

def schema_db():
    import sqlite3
    p = P('/var/lib/xuanjun-customer-center/center.sqlite')
    need(p.resolve() == p and p.is_file(), 31)
    return sqlite3.connect(p.as_uri() + '?mode=ro', uri=True, timeout=5)

(code, _), _ = bundle('a2b11a3b8e5b95c71d1014a3dc6554cc7ddccc6cf7ab5f9c9a2cdda69de1915a')
compatible = code.get('compatible')
need(callable(compatible), 69)
with stage(34):
    compatible(schema_db, False)
with stage(35):
    compatible(schema_db, True)
PY
