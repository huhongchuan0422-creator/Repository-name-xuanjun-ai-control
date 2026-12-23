#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import subprocess,ast
app=Path('/usr/local/lib/xuanjun-customer-center/scripts')
unit='xuanjun-customer-center.service'
if subprocess.call(['systemctl','is-active','--quiet',unit]):raise SystemExit(31)
bits=0
root=Path('/run/credentials')/unit
for index,group in enumerate(('enterprise-model','enterprise-acp')):
 files=[root/(group+k) for k in ('.json','-key.pem','-client.pem','-ca.pem')]
 if all(p.is_file() for p in files):bits|=1<<index
 if any(p.exists() for p in files):bits|=1<<(index+2)
for p in ('pr122_customer_ops.py','enterprise_listener.py'):
 tree=ast.parse((app/p).read_bytes())
 symbols={n.name for n in ast.walk(tree) if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef))}
 if 'enterprise_execution_stream' in symbols:bits|=16
 if 'acp_initialize' in symbols:bits|=32
if bits==0:raise SystemExit(100)
if bits!=63:raise SystemExit(100+bits)
PY