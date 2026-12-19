#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import hashlib,sys,shutil
p=Path('/var/lib/xj-cloud-release-intake/pr122-locale21-35986e040f06')
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
if not p.is_dir():sys.exit(20)
if not (p/'ok').exists():sys.exit(21 if not (p/'before').exists() else 22)
if conf.read_bytes()!=(p/'before').read_bytes():sys.exit(23)
if hashlib.sha256((p/'after2').read_bytes()).hexdigest()!=(p/'ok').read_text():sys.exit(24)
if shutil.disk_usage(p).free<134217728:sys.exit(25)
PY
