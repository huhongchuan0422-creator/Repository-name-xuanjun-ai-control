#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,pwd,subprocess,json,re
from pathlib import Path
def units(*cmd):
 return {x.split()[0] for x in subprocess.check_output(['systemctl',*cmd,'--no-legend','--no-pager','--plain'],text=True).splitlines() if x.strip() and re.fullmatch(r'[a-zA-Z0-9@_.-]*(?:customer-center|center-qa|center-full|center-isolated|center-test)[a-zA-Z0-9@_.-]*\.service',x.split()[0])}
live=units('list-units','--type=service','--state=running')
allunits=units('list-unit-files','--type=service')|live
prod='xuanjun-customer-center.service'
d={'active':len(live),'other':len(allunits-{prod}),'full':0,'unknown':0,'primary':prod in live}
for unit in live-{prod}:
 try:
  pid=int(subprocess.check_output(['systemctl','show',unit,'-p','MainPID','--value']))
  p=Path('/proc')/str(pid)/'root'/'run/credentials'/unit/'runtime.json'
  v=json.loads(p.read_bytes()).get('deployment_profile','FULL')
  d['full']+=int(v=='FULL')
 except Exception:d['unknown']+=1
fd=os.open('/tmp/xj-sh-capacity-centerfull1467-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
