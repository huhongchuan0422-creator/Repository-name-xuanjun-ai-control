#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,re,sqlite3
from pathlib import Path
order='XJT54e68e80adeacefe0880db272d5a'
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.execute('PRAGMA query_only=ON')
row=db.execute('SELECT uid FROM center_stored_wechat_orders WHERE out_trade_no=?',(order,)).fetchone()
if not row or hashlib.sha256(row[0].encode()).hexdigest()!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':
 raise SystemExit(21)
uid=row[0]
flags=1
earned=db.execute("""SELECT coalesce(sum(b.share),0) FROM enterprise_charges b JOIN enterprise_terms t
ON t.org=b.org AND t.version=b.terms WHERE t.partner=? AND b.paid>b.refunded""",(uid,)).fetchone()[0]
spent=db.execute("SELECT coalesce(sum(amount),0) FROM partner_withdrawals WHERE partner=? AND state!='returned'",(uid,)).fetchone()[0]
if earned>spent:flags|=2
if db.execute("SELECT 1 FROM links WHERE user_id=? AND channel='WECHAT_MINI' AND active=1",(uid,)).fetchone():flags|=4
if db.execute('SELECT 1 FROM partner_withdrawals WHERE partner=?',(uid,)).fetchone():flags|=8
path=b'/customer/center/wechat/topup-notify/'+order.encode()
for log in sorted(Path('/var/log/nginx').glob('*access*.log'))[:20]:
 if not log.is_file() or log.is_symlink():continue
 with log.open('rb') as f:
  f.seek(max(0,log.stat().st_size-2*1024*1024))
  for line in f:
   if path not in line:continue
   match=re.search(rb'"POST [^"]+" (\d{3}) ',line)
   if match:
    flags|=16
    if match[1]==b'204':flags|=32
raise SystemExit(110+flags)
PY
