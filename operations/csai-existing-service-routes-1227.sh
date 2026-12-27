#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,subprocess
units=subprocess.check_output(['systemctl','list-units','--type=service','--state=running','--plain','--no-legend'],text=True)
names=[x.split()[0].lower() for x in units.splitlines() if x.strip()]
names=[x for x in names if x!='xuanjun-customer-center.service']
data=subprocess.run(['nginx','-T'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=8).stdout.decode(errors='ignore')
paths=' '.join(re.findall(r'(?m)^\s*location\s+([^{}\n]{1,160})',data)).lower()
tests=[any(re.search(p,n) for n in names) for p in ['kefu|support|customer[-_]?service|csai|ai[-_]?cs|chatbot','telegram|tg[-_]bot','feishu|lark','openclaw','crm']]
tests.extend([bool(re.search(p,paths)) for p in ['feishu|lark|telegram','kefu|support|chatbot|ai[-_]?cs|customer[-_]?service']])
raise SystemExit(90+sum(1<<i for i,b in enumerate(tests) if b))
PY