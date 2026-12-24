#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import json,subprocess
from pathlib import Path
bits=0
for i,unit in enumerate(('xuanjun-customer-center.service','xuanjun-enterprise-api.service')):
 pid=int(subprocess.check_output(['systemctl','show','-p','MainPID','--value',unit]).strip() or b'0')
 if pid<=1:continue
 bits|=1<<(i*3)
 root=Path(f'/proc/{pid}/root/run/credentials')/unit
 for j,(config,prefix,merchant) in enumerate((
  ('enterprise-wechat-native.json','enterprise-wechat','1006993578'),
  ('enterprise-wechat-transfer.json','enterprise-wechat-transfer','1011288027'))):
  p=root/config
  if not p.is_file():continue
  row=json.loads(p.read_bytes())
  if str(row.get('sp_mchid',row.get('mchid','')))!=merchant:continue
  if all((root/f'{prefix}-{kind}-key.pem').is_file() for kind in ('signing','public')):
   bits|=1<<(i*3+j+1)
raise SystemExit(80+bits)
PY
