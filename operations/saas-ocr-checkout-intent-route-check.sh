#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,subprocess
from pathlib import Path
vhost=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
dump=subprocess.check_output(['/usr/sbin/nginx','-T'],stderr=subprocess.PIPE,text=True)
routes=[s.strip() for s in dump.splitlines() if 'location ' in s and '/customer/checkout/start/' in s]
if any('speech-to-text' in s and 'document-ocr' not in s for s in routes):
    raise SystemExit(141 if any('speech-to-text' in s and 'document-ocr' not in s for s in vhost.splitlines() if 'location ' in s and '/customer/checkout/start/' in s) else 142)
if not routes:raise SystemExit(143)
raise SystemExit(144)
PY
