#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import json,re,subprocess
root=Path('/usr/local/lib/xuanjun-customer-center/scripts')
http=(root/'pr122_customer_http.py').read_text()
provider=(root/'pr122_customer_providers.py').read_text()
cfg=json.loads(Path('/etc/xuanjun-customer-center/runtime.json').read_bytes())
providers=cfg.get('providers',{})
n=subprocess.run(['nginx','-T'],capture_output=True,text=True,check=True,timeout=12).stdout
locations=re.findall(r'(?m)^\s*location\s+([^{}\n]+)\{',n)
bits=[
 'webhooks/feishu' in http and 'def feishu(' in provider,
 'webhooks/telegram' in http and 'def telegram(' in provider,
 bool(providers.get('feishu')),
 bool(providers.get('telegram')),
 any('feishu' in r.lower() or 'lark' in r.lower() for r in locations),
 any('telegram' in r.lower() for r in locations),
 ('pending_links' in http and 'confirm_link' in http),
]
raise SystemExit(80+sum(1<<i for i,value in enumerate(bits) if value))
PY
