#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
p=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219/login-feedback-820f5ff92425ff7f')
def get(f):
 if f.resolve()!=f or not f.is_file():raise SystemExit(21)
 return f.read_bytes()
sha=lambda f:hashlib.sha256(get(f)).hexdigest()
if get(p/'state')!=b'ACTIVE':raise SystemExit(22)
if sha(app/'CUSTOMER_MANIFEST.json')!=json.loads(get(p/'plan'))['new']:raise SystemExit(23)
for i,(n,h) in enumerate({"deploy/pr122-customer-center/ui/management/app.css":"f6661d21b1caf16f21c312d6fd72fe59b25e5388dccc2e2431629e51eab318a7","deploy/pr122-customer-center/ui/management/app.js":"bd47988d028ca46b19bbc70ca9e6c13e2fc4f8ea12ea3aa3272684d8f3ae2bc4","deploy/pr122-customer-center/ui/management/index.html":"0a6f8a62afc10e9f18394033c63a22d97b69a06adbbda9839b040a47a2f6de66","scripts/community_mail_delivery.py":"c5ba88dec3757e6dcf1bcfa61462fc88d0a4bdb0979dac73180b75883f290f73","scripts/pr122_customer_http.py":"dbd9f7279cabe35e2e33dd03f90c584804af7161d0c3030ccf7e82f8c72f1839"}.items()):
 if sha(app/n)!=h:raise SystemExit(30+i)
PY
