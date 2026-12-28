#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,re,subprocess
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
before=manifest.read_bytes()
rows={i['path']:i for i in json.loads(before)['files']}
def pin(name):
 row=rows.get(name)
 path=root/name
 if row is None or not path.is_file() or path.resolve()!=path:return b''
 raw=path.read_bytes()
 assert len(raw)==row['size'] and hashlib.sha256(raw).hexdigest()==row['sha256']
 return raw
reg=pin('scripts/registered_customer_projects.py')
workspace=pin('scripts/center_project_workspace.py')
http=pin('scripts/pr122_customer_http.py')
ops=pin('scripts/pr122_customer_ops.py')
service=pin('scripts/community_center_saas.py')
def pid():
 return int(subprocess.check_output(['/usr/bin/systemctl','show','xuanjun-customer-center.service','-p','MainPID','--value'],timeout=5))
current=pid()
args=(Path('/proc')/str(current)/'cmdline').read_bytes().split(bytes([0]))
direct=str(root/'boot.py').encode() in args
assert current>1 and pid()==current and manifest.read_bytes()==before and http and ops
bits=int(b'class CustomerProjects' in reg)|(2 if b'bound_workspace_sources' in http and b'registered_customer_projects' in http else 0)|(4 if b'project-workspace/' in http and b'def read(' in workspace else 0)|(8 if re.search(rb'\bsaas_factory\b|workspace_sources\s*=',ops) else 0)|(16 if b'class CenterSaas' in service else 0)|(32 if direct else 0)
raise SystemExit(136+bits)
PY
