#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import json,hashlib,subprocess,stat,os
app=P('/usr/local/lib/xuanjun-customer-center')
state=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/checkout-867a69891c8803aa93')
if not state.is_dir() or state.resolve()!=state:raise SystemExit(100)
def sha(p):
 assert p.resolve()==p and p.is_file()
 return hashlib.sha256(p.read_bytes()).hexdigest()
snap=json.loads((state/'snapshot').read_bytes())
if snap['raw']!=sha(app/'CUSTOMER_MANIFEST.json'):raise SystemExit(101)
if not all(sha(app/k)==v for k,v in snap['files'].items()):raise SystemExit(102)
conf=P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
if sha(conf)!=sha(state/'nginx-before'):raise SystemExit(103)
if (state/'status').exists():raise SystemExit(104)
subprocess.run(['systemctl','is-active','--quiet','xuanjun-customer-center.service'],check=True)
out=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,check=True).stdout
if b'/customer/checkout/' in out:raise SystemExit(105)
if b'/global-orbit/' not in out or b'/downloads/' not in out:raise SystemExit(106)
if not stat.S_ISSOCK(P('/run/xuanjun-customer-api/http.sock').stat().st_mode):raise SystemExit(107)
log=subprocess.run(['/usr/bin/journalctl','-u','nginx','--since','2026-12-26 17:40:27 UTC','--until','2026-12-26 17:40:59 UTC','--no-pager','-n','60'],capture_output=True,timeout=15).stdout
if b'[emerg]' in log:raise SystemExit(112)
if b'permission denied' in log.lower():raise SystemExit(113)
PY
