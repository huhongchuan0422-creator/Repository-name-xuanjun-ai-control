#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from hashlib import sha256
import json
from pathlib import Path

app = Path('/usr/local/lib/xuanjun-customer-center')
name = 'scripts/customer_feedback.py'
source = app / name
manifest = app / 'CUSTOMER_MANIFEST.json'
if source.resolve() != source or manifest.resolve() != manifest or not source.is_file():
    raise SystemExit(71)
metadata = [row for row in json.loads(manifest.read_bytes())['files'] if row['path'] == name]
data = source.read_bytes()
digest = sha256(data).hexdigest()
if len(metadata) != 1 or (metadata[0]['sha256'], metadata[0]['size']) != (digest, len(data)):
    raise SystemExit(72)
if digest != 'a97a9aaa6b99419595899d1b5c58e542aa1afff65aa000fdc0f1f3d95f067247':
    raise SystemExit(73)
print('CUSTOMER_FEEDBACK_PREIMAGE_MATCH')
PY
