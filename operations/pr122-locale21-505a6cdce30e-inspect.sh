#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import sys,hashlib
from pathlib import Path
p=Path('/var/lib/xj-cloud-release-intake/pr122-locale21-505a6cdce30e')
q=Path('/var/lib/xuanjun-saas-catalog/public/catalog.json')
assert q.resolve()==q and hashlib.sha256(q.read_bytes()).hexdigest()=='ab0a75ab7983b6dd426ab06682750d415c2428d61cf8b4d9e99d093a9f1c4aea'
s=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_bytes()
if s==(p/'before').read_bytes():sys.exit(0)
if s==(p/'after2').read_bytes():sys.exit(20)
sys.exit(21)
PY
