#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import re,subprocess
from pathlib import Path
j=subprocess.run(['journalctl','-u','nhww.service','-n','45','--no-pager','-o','cat'],capture_output=True,text=True).stdout
if 'ERR_MODULE_NOT_FOUND' in j:raise SystemExit(61)
if 'SyntaxError' in j:raise SystemExit(62)
if 'EADDRINUSE' in j:raise SystemExit(63)
if re.search(r'SQLITE|database is|unable to open database',j,re.I):raise SystemExit(64)
if 'ReferenceError' in j:raise SystemExit(65)
if 'TypeError' in j:raise SystemExit(66)
if re.search(r'EACCES|permission denied',j,re.I):raise SystemExit(67)
if subprocess.run(['systemctl','is-active','--quiet','nhww.service']).returncode:raise SystemExit(68)
raise SystemExit(69)
PY
