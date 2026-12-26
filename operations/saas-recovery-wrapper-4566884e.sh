#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,sys,subprocess,hashlib
from pathlib import Path
def field(unit,key):
    return subprocess.check_output(['systemctl','show','--value','-p',key,'xuanjun-customer-delivery.'+unit],stderr=subprocess.DEVNULL,timeout=8).decode().strip()
if field('timer','ActiveState')!='active':sys.exit(93)
if field('service','User')!='xuanjun-customer':sys.exit(94)
if field('service','Result')!='success':sys.exit(96)
start=field('service','ExecStart')
if not re.search(r'\bworker\b',start):sys.exit(97)
root=Path('/usr/local/lib/xuanjun-customer-center')
allowed={'e5ef55a3c6decf75006199abf1b95717cb398dce375eea76163bce6fca0ca1e2','e01ab2d322224ed1720f50de1dcb217cbdb2c7668f33d4ec0290f2c918879024'}
if 'from scripts.pr122_customer_ops import main' not in (root/'boot.py').read_text():sys.exit(98)
if str(root/'boot.py')+' worker' in start:sys.exit(0)
for path in re.findall(r'(/usr/local/(?:lib|s?bin)/[A-Za-z0-9._/-]+)\s+worker\b',start):
    p=Path(path)
    if '..' in p.parts or not p.is_file() or p.resolve()!=p:continue
    s=p.stat()
    if s.st_uid!=0 or s.st_mode&0o022 or s.st_size>131072:continue
    b=p.read_bytes()
    if hashlib.sha256(b).hexdigest() in allowed:sys.exit(0)
    if b'/usr/local/lib/xuanjun-customer-center' in b and b'boot.py' in b and b'os.execv' in b and b'xuanjun-customer-delivery.service' in b and b'worker' in b:sys.exit(0)
    sys.exit(99)
sys.exit(100)
PY
