#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast, json, sqlite3, subprocess, time
from pathlib import Path

root=Path('/usr/local/lib/xuanjun-customer-center')
db=Path('/var/lib/xuanjun-customer-center/center.sqlite')
assert root.resolve()==root and db.resolve()==db and db.is_file()
now=int(time.time())
source=(root/'scripts/community_mail_delivery.py').read_text(encoding='utf-8')
tree=ast.parse(source)
strict=False
model_label=False
for node in ast.walk(tree):
    if not isinstance(node,ast.Subscript) or not isinstance(node.value,ast.Dict):
        continue
    keys={key.value for key in node.value.keys if isinstance(key,ast.Constant) and isinstance(key.value,str)}
    if {'price','grant','bind-authenticator'}<=keys:
        strict=True
        model_label=bool(keys & {'pool_save','pool_account','pool_account_save','model_pool_save'})
print('MAIL_TEMPLATE', 'STRICT_LEGACY_ADMIN_ACTIONS' if strict and not model_label else 'OTHER')
allowed={'PENDING','ACCEPTED','UNKNOWN','DELIVERED','SENT','FAILED','CANCELLED','SENDING','INFLIGHT','NOT_SUBMITTED','DEFINITE_REJECTED'}
def status(value):
    return value if value in allowed else 'OTHER'
def unit(unit_name):
    state=subprocess.run(['systemctl','is-active',unit_name],capture_output=True,text=True,check=False,timeout=5).stdout.strip()
    return state if state in ('active','inactive','activating','failed') else 'other'
with sqlite3.connect(db.as_uri()+'?mode=ro',uri=True,timeout=5) as con:
    con.execute('PRAGMA query_only=ON')
    con.execute('BEGIN')
    row=con.execute("""
        SELECT o.id,o.status,CASE WHEN o.at>=? THEN 'CURRENT' ELSE 'RECENT' END
        FROM outbox AS o
        WHERE o.kind='ADMIN_STEP' AND o.at>=?
          AND EXISTS (SELECT 1 FROM challenges AS c
                      WHERE c.user_id=o.user_id AND c.kind='admin-step'
                        AND c.used=0 AND c.expires>? AND c.expires=o.at+300)
        ORDER BY o.at DESC,o.rowid DESC LIMIT 1
        """,(now-45,now-300,now)).fetchone()
    provider='NO_ACTIVE_CHALLENGE'
    outbox='NO_ACTIVE_CHALLENGE'
    age='NONE'
    if row:
        outbox=status(row[1]);age=row[2];provider='NO_ATTEMPT'
        if con.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='mail_provider_attempts'").fetchone():
            attempt=con.execute("""SELECT outcome FROM mail_provider_attempts WHERE message_key=?
                                   ORDER BY created DESC,rowid DESC LIMIT 1""",('outbox:'+row[0],)).fetchone()
            if attempt:provider=status(attempt[0])
        else:provider='NO_ATTEMPT_TABLE'
print('MAIL_QUEUE',outbox,provider,age)
print('MAIL_UNITS',unit('xuanjun-customer-delivery.timer'),unit('xuanjun-customer-delivery.service'))
PY
