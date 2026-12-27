#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import json
app=Path('/usr/local/lib/xuanjun-customer-center')
rows=json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']
manifest={r['path']:r['sha256'] for r in rows}
def read(n):
    path='scripts/'+n+'.py'
    p=app/path
    if p.resolve()!=p or not p.is_file() or sha256(p.read_bytes()).hexdigest()!=manifest.get(path):raise SystemExit(125)
    return p.read_bytes().decode('utf-8-sig').replace('\r\n','\n')
chat=read('enterprise_chats')
http=read('pr122_customer_http')
flags=0
if manifest['scripts/enterprise_chats.py']!='3d4108817c27526fe3b34cc340200d411a988a195565639b372a5a24a770c005':flags|=1
if manifest.get('scripts/enterprise_task_link.py')!='f2848e8a083c241c1c7739ddc739db8583b853b8d0bf37b6e755bc594360cf12':flags|=2
if chat.count('    if reply is not None:\n        aad=message_context(')!=1:flags|=4
if 'from scripts.quota_pool import finish' in chat:flags|=8
if http.count('                            result=admin_step.dispatch(center,uid,token,body,auth)')!=1:flags|=16
if 'app.workspace_sources' not in http:flags|=32
if 'center.management_workspace=' in http:flags|=64
raise SystemExit(flags)
PY
