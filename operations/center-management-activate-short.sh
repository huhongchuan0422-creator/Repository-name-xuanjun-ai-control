#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,io,pathlib,zipfile,subprocess,sys
d='c9533020bb06c24327fbad5fa877b0648d8392a1d973cca2ba481546e5faae1e'
p=pathlib.Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+d+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=17811:raise SystemExit('ENTRY')
b=p.read_bytes()
if hashlib.sha256(b).hexdigest()!=d:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(b)) as z:
 if z.namelist()!=['center-management-activate.sh', 'center-management-verify.sh', 'center-management-rollback.sh']:raise SystemExit('MEMBER')
 raw=z.read('center-management-activate.sh')
if hashlib.sha256(raw).hexdigest()!='a74b2794b8f63d54556dc8e8dc277adad7f349a28957cc28fdde1fbe6e062f44':raise SystemExit('SCRIPT')
sys.exit(subprocess.run(['/bin/bash','-s'],input=raw).returncode)
PY
