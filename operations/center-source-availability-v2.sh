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
checks=[('campaign_ready','settings',"k='web23_registration_v1' AND json_valid(v) AND json_extract(v,'$.enabled')=1 AND json_extract(v,'$.singleTenantVerified')=1 AND json_extract(v,'$.rosterVerified')=1"),
('new_customer','settings',"k='web23_registration_v1' AND json_extract(v,'$.newVerifiedEligible')=1"),
('voucher_history','settings',"k='web23_registration_v1' AND json_extract(v,'$.voucherHistoryVerified')=1"),
('sequence','settings',"k='web23_registration_v1' AND json_extract(v,'$.globalOrderVerified')=1"),
('budget','settings',"k='web23_registration_v1' AND json_type(v,'$.allocation')='object'"),
('pool','web23_pool','id=1'),
('synced','web23_progress',"id=1 AND status='synced'"),
('partial','web23_progress',"id=1 AND status='partial'"),
('unresolved','web23_progress',"id=1 AND status IN ('retry','gap','catchup')"),
('verified_registration','web23_census',"state='eligible'"),
('missing_voucher','web23_census',"state='eligible' AND NOT EXISTS (SELECT 1 FROM web23_voucher v WHERE v.account=web23_census.uid)")]
data={'center':inspect('/var/lib/xuanjun-customer-center/center.sqlite',checks),
'workspace':{name:'present' if Path(path).exists() else 'absent' for name,path in [
('config','/etc/xuanjun-desktop/config.json'),('release','/opt/xuanjun-desktop/current'),
('registry','/var/backups/xuanjun-desktop/current.json'),('state','/var/lib/xuanjun-desktop/workspace.sqlite')]}}
fd=os.open('/tmp/xj-sh-capacity-eco-source-availability-v2.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as stream:
    json.dump(data,stream);stream.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
print('SOURCE_AVAILABILITY_CHECKED')
PY
