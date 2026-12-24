#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,sqlite3,subprocess
from pathlib import Path

flags=0
source=Path('/usr/local/lib/xuanjun-customer-center/scripts')
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.execute('PRAGMA query_only=ON')
rows=db.execute("""SELECT a.id FROM accounts a JOIN enterprise_account_links l ON a.id=l.account
JOIN enterprise_members m ON m.id=l.member JOIN enterprise_orgs o ON o.id=m.org
WHERE a.verified=1 AND m.enabled=1 AND m.role='admin' AND o.name=?""",
('玄钧客户端联调测试企业 01',)).fetchall()
if len(rows)==1 and hashlib.sha256(rows[0][0].encode()).hexdigest()=='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':
 flags|=1
 if db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='center_stored_accounts'").fetchone() and db.execute('SELECT 1 FROM center_stored_accounts WHERE uid=?',rows[0]).fetchone():
  flags|=2
if (source/'center_stored.py').is_file():flags|=4
if (source/'community_wechat_sp_readonly.py').is_file() and (source/'community_wechat_sp_verification.py').is_file():flags|=8
pid=int(subprocess.check_output(['systemctl','show','-p','MainPID','--value','xuanjun-customer-center.service']).strip() or b'0')
if pid>1:flags|=16
if Path('/var/lib/xj-enterprise-wechat-intake/recipient/7abbbc948b86c76a20b1099000d1f69268ba2bda5673a53e0fd81d1dc9873092/enterprise-wechat-native.json').is_file():flags|=32
raise SystemExit(120+flags)
PY
