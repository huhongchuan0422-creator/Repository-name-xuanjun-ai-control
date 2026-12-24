#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import json,subprocess
from pathlib import Path
pid=int(subprocess.check_output(['systemctl','show','-p','MainPID','--value','xuanjun-customer-center.service']))
if pid<=1:raise SystemExit(60)
root=Path(f'/proc/{pid}/root/run/credentials/xuanjun-customer-center.service')
bits=0
for i,(name,merchant) in enumerate((('native','1006993578'),('transfer','1011288027'))):
 p=root/f'enterprise-wechat-{name}.json'
 if not p.is_file():continue
 cfg=json.loads(p.read_bytes())
 if str(cfg.get('sp_mchid',cfg.get('mchid','')))!=merchant:continue
 bits|=1<<(2*i)
 prefix='enterprise-wechat' if name=='native' else 'enterprise-wechat-transfer'
 if all((root/f'{prefix}-{kind}-key.pem').is_file() for kind in ('signing','public')):
  bits|=2<<(2*i)
raise SystemExit(80+bits)
PY
