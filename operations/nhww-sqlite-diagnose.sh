#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import subprocess,re
j=subprocess.run(['journalctl','-u','nhww.service','-n','80','--no-pager','-o','cat'],capture_output=True,text=True).stdout
rules=[r'database or disk is full|SQLITE_FULL',r'readonly database|SQLITE_READONLY',r'no such (table|column)',r'database is locked|SQLITE_BUSY',r'unable to open database|SQLITE_CANTOPEN',r'malformed|SQLITE_CORRUPT',r'UNIQUE constraint',r'NOT NULL constraint',r'disk I/O error|SQLITE_IOERR']
for line in reversed(j.splitlines()):
 for i,rule in enumerate(rules):
  if re.search(rule,line,re.I):raise SystemExit(71+i)
raise SystemExit(80)
PY
