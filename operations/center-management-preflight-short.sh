#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,io,pathlib,zipfile,subprocess,sys
d='a12789ccbb66212881a0c74189cd6a5026a60bc2516eea0ce94f998fe12c0c7a'
p=pathlib.Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+d+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=5955:raise SystemExit('ENTRY')
b=p.read_bytes()
if hashlib.sha256(b).hexdigest()!=d:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(b)) as z:
 if z.namelist()!=['center-management-preflight.sh']:raise SystemExit('MEMBER')
 raw=z.read('center-management-preflight.sh')
if hashlib.sha256(raw).hexdigest()!='ff6361dfbf4e1abe798673e93831ea341a103970583968ee4d2d71b6fa367cfd':raise SystemExit('SCRIPT')
sys.exit(subprocess.run(['/bin/bash','-s'],input=raw).returncode)
PY
