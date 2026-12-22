#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,stat,json,pwd,hashlib
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
names=["CUSTOMER_MANIFEST.json","deploy/pr122-customer-center/ui/management/app.css","deploy/pr122-customer-center/ui/management/app.js","deploy/pr122-customer-center/ui/management/index.html","scripts/acp_transport.py","scripts/admin_step.py","scripts/chat_files.py","scripts/community_mail_delivery.py","scripts/discussion.py","scripts/enterprise_accounts.py","scripts/enterprise_chats.py","scripts/enterprise_ledger.py","scripts/enterprise_models.py","scripts/enterprise_sections.py","scripts/enterprise_services.py","scripts/live_content.py","scripts/meeting.py","scripts/pr122_customer_http.py"]
def digest(n):
 try:
  p=app/n
  if p.resolve()!=p:return 'UNSAFE_PATH'
  with os.fdopen(os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as f:
   st=os.fstat(f.fileno())
   if not stat.S_ISREG(st.st_mode) or st.st_size>33554432:return 'UNSUPPORTED'
   return hashlib.sha256(f.read()).hexdigest()
 except FileNotFoundError:return 'MISSING'
 except OSError:return 'UNREADABLE'
d={n:digest(n) for n in names}
d['stable']=all(digest(n)==v for n,v in d.items())
fd=os.open('/tmp/xj-sh-capacity-centeradmin1464-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
