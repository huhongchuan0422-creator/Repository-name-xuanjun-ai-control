#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import zipfile,subprocess,stat,ast
u='xj-preview-9d08541e'
if subprocess.run(['systemctl','is-active','--quiet',u]).returncode:raise SystemExit(31)
r=Path('/run')/u
d=Path('/var/lib')/u
if not (r/'admin.sock').is_socket(): raise SystemExit(32)
def regular(p):
 return not p.is_symlink() and p.is_file()
p=r.with_suffix('.pyz')
if not regular(p) or not zipfile.is_zipfile(p):raise SystemExit(33)
with zipfile.ZipFile(p) as z:
 paths=[n for n in z.namelist() if n.endswith('.py')]
 def has(n):return any(x.split('/')[-1]==n+'.py' for x in paths)
 def impl():
  for n in paths:
   if z.getinfo(n).file_size>4000000:continue
   b=z.read(n)
   if b'authorize_change' in b and any(isinstance(t,(ast.FunctionDef,ast.AsyncFunctionDef)) and t.name=='authorize_change' for t in ast.walk(ast.parse(b))):return True
  return False
 facts=[(r/'model-enrollment.sock').is_socket(),any(regular(x/'model-intake-event.json') for x in (r,d)),has('trial_listener'),has('project_event_source'),impl(),has('uk_center_service')]
 raise SystemExit(100+sum(1<<i for i,v in enumerate(facts) if v))
PY
