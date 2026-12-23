#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xj-report-qa01.service || exit 21
systemctl is-active --quiet xj-report-qa01.socket || exit 22
pid=$(systemctl show --value --property MainPID xuanjun-customer-center.service)
test "$pid" -gt 1 || exit 23
root="/proc/$pid/root/run/credentials/xuanjun-customer-center.service"
test -f "$root/runtime.json" || exit 24
export MODELCRED=0 LINK=0
if test -f "$root/enterprise-model.json" && test -f "$root/enterprise-model-ca.pem" && test -f "$root/enterprise-model-client.pem" && test -f "$root/enterprise-model-key.pem";then export MODELCRED=1;fi
if test -f /usr/local/lib/xuanjun-customer-center/scripts/enterprise_task_link.py;then export LINK=1;fi
runuser -u xuanjun-customer -- /usr/bin/python3 -IB - <<'PY'
import sqlite3,os,time,hashlib,json
c=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
c.execute('PRAGMA query_only=ON')
c.execute('BEGIN')
rows=c.execute("SELECT a.id,o.id FROM accounts a JOIN enterprise_account_links l ON a.id=l.account JOIN enterprise_members m ON m.id=l.member JOIN enterprise_orgs o ON m.org=o.id WHERE a.verified=1 AND m.enabled=1 AND m.role='admin' AND o.name=?",('玄钧客户端联调测试企业 01',)).fetchall()
if len(rows)!=1 or hashlib.sha256(rows[0][0].encode()).hexdigest()!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':raise SystemExit(25)
org=rows[0][1]
tables={r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
now=int(time.time())
rate='enterprise_rates' in tables and bool(c.execute("SELECT 1 FROM enterprise_rates WHERE org=? AND effective<=? LIMIT 1",(org,now)).fetchone())
rule={}
if 'model_policies' in tables:
 r=c.execute("SELECT config FROM model_policies WHERE project IN (?, 'enterprise') ORDER BY project='enterprise' LIMIT 1",('org/'+org,)).fetchone()
 if r:rule=json.loads(r[0])
refs=set(rule.get('accounts',[]))|{s[0] for s in rule.get('slots',[]) if s}
subs=live=False
for account in refs:
 if 'model_pool' in tables and c.execute("SELECT 1 FROM model_pool WHERE id=? AND json_extract(entry,'$.kind')='subscription' AND json_extract(entry,'$.enabled')=1",(account,)).fetchone():
  subs=True
  if 'model_capacity' in tables and c.execute("SELECT 1 FROM model_capacity WHERE id=? AND observed<=? AND expires>? AND json_extract(data,'$.available')=1 AND json_extract(data,'$.remaining') IS NOT NULL",(account,now,now)).fetchone():live=True
flags=[rate,rule.get('auto',False),subs,live,os.getenv('MODELCRED')=='1',os.getenv('LINK')=='1']
c.close()
raise SystemExit(70+sum((1<<i) for i,v in enumerate(flags) if v))
PY