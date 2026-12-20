#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import json,sqlite3,os,pwd,stat,time
from pathlib import Path
from contextlib import closing
def inspect(file,checks):
    path=Path(file)
    if not path.exists():return {'database':'absent'}
    if path.resolve(strict=True)!=path or not path.is_file():raise RuntimeError('PATH')
    with closing(sqlite3.connect(path.as_uri()+'?mode=ro',uri=True,timeout=3)) as db:
        db.execute('PRAGMA query_only=ON')
        db.execute('BEGIN')
        result={'database':'ready'}
        for key,table,query in checks:
            if not db.execute("SELECT 1 FROM sqlite_master WHERE name=? AND type='table'",(table,)).fetchone():
                result[key]='absent'
                continue
            try:result[key]='present' if db.execute('SELECT 1 FROM '+table+' WHERE '+query+' LIMIT 1').fetchone() else 'empty'
            except sqlite3.OperationalError:result[key]='unverified'
        return result
now=str(int(time.time()))
common=[('directory','collaboration_workspace_memberships','revoked_at IS NULL'),('payment','collab_membership',"verified=1 AND revoked=0 AND length(trim(receipt))>0 AND until>since"),('orders','common_order_execution','1'),('usage','model_usage_events','1')]
data={'center':inspect('/var/lib/xuanjun-customer-center/center.sqlite',common+[
('authority','settings',"k='authority_revision' AND cast(v AS INTEGER)>0"),
('contract','projects',"active=1 AND length(trim(authority_ref))>0 AND expires>"+now),
('campaign','settings',"k='web23_registration_v1'"),
('registration','web23_registration','1'),('referrals','web23_registration','referrer IS NOT NULL'),
('vouchers','web23_voucher','expires>'+now),('gifts','web23_tool_grants','revoked IS NULL AND expires>'+now),
('packs','web23_pack_policy','1'),('subscription','web23_subscription','1')]),
'workspace':inspect('/var/lib/xuanjun-desktop/workspace.sqlite',common+[
('production','deployment_scope',"environment='production'"),
('party','collab_party','1'),('active_customer','auth_users',"enabled=1 AND role='customer'")])}
fd=os.open('/tmp/xj-sh-capacity-eco-source-availability-v1.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as stream:
    json.dump(data,stream);stream.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
print('SOURCE_AVAILABILITY_CHECKED')
PY
