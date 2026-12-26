#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,sys,subprocess
from pathlib import Path
def field(unit,key):
    return subprocess.check_output(['systemctl','show','--value','-p',key,'xuanjun-customer-delivery.'+unit],stderr=subprocess.DEVNULL,timeout=8).decode().strip()
if field('timer','ActiveState')!='active':sys.exit(93)
if field('service','User')!='xuanjun-customer':sys.exit(94)
root=Path('/usr/local/lib/xuanjun-customer-center')
unit=Path(field('service','FragmentPath'))
if not unit.is_file() or unit.name!='xuanjun-customer-delivery.service':sys.exit(97)
lines=[l.strip() for l in unit.read_text().splitlines() if l.strip().startswith('ExecStart=')]
cmd=field('service','ExecStart')
if not cmd:sys.exit(98)
if len(lines)!=1:sys.exit(99)
def matches(s):
    return str(root/'boot.py')+' worker' in s or ('boot.py worker' in s and field('service','WorkingDirectory')==str(root))
if matches(cmd) and field('service','Result')=='success':sys.exit(0)
if matches(lines[0]) and not field('service','DropInPaths') and field('service','Result')=='success' and 'worker' in cmd:sys.exit(0)
if field('service','Result')!='success':sys.exit(96)
if 'worker' not in cmd:sys.exit(111 if 'worker' not in lines[0] else 112)
if 'boot.py' in cmd:sys.exit(113)
if 'customer-center' in cmd:sys.exit(114)
if 'worker' in lines[0]:sys.exit(115)
sys.exit(116)
PY
