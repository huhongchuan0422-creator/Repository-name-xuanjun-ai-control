#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
r=P('/usr/local/lib/xuanjun-customer-center')
import sqlite3,shutil,stat
expected={"scripts/pr122_customer_changes.py":"fca0fbe10e8fb7f200a83ed00b81d4095bc75e2c053d4b7e2260f980cb655c34","scripts/pr122_customer_geo.py":"7c58c80aa616bc93d3759b80a57c960c2f307bf5c887e6a76131400c17bae926","scripts/pr122_customer_ops.py":"dbf656792d82913daaef0db15ccad20ada7b2186472eb010a1a103b137ca5aeb","scripts/pr122_customer_profile.py":"b23d8bb8c9d355d4a557ec38bd624d0f768430638398dccc3463a463c7042042","scripts/pr122_customer_http.py":"4748a514088304146df402315f6bb1d975dab9a70ed077b3cc736897370860a9"}
extra=["scripts/pr122_customer_geo_search.py","scripts/pr122_customer_geo_site.py","deploy/pr122-customer-center/geo-brand-starter.json","deploy/pr122-customer-center/xuanjun-customer-geo.service","deploy/pr122-customer-center/xuanjun-customer-geo.timer","scripts/pr122_customer_geo_public.py"]
d={}
manifest=(r/'CUSTOMER_MANIFEST.json').read_bytes()
d['manifest']=sha(manifest)
rows=json.loads(manifest)['files']
d['count']=len(rows)
d['tree_ok']=all((r/x['path']).resolve()==r/x['path'] and (r/x['path']).is_relative_to(r) and sha((r/x['path']).read_bytes())==x['sha256'] for x in rows)
d['matched']={k:sha((r/k).read_bytes())==v for k,v in expected.items()}
d['new_missing']=all(not os.path.lexists(r/k) for k in extra)
d['unit_free']=all(not os.path.lexists('/etc/systemd/system/xuanjun-customer-geo.'+n) for n in ['service','timer'])
d['patch']=bool(shutil.which('patch'))
d['git']=bool(shutil.which('git'))
d['spaceMB']=[shutil.disk_usage(p).free//1048576 for p in ['/var','/usr/local/lib','/etc']]
d['storageMB']=sum(x['size'] for x in rows)//1048576
etc=P('/etc/xuanjun-customer-center')
for name in ('config','runtime'):
 p=etc/(name+'.json')
 d[name+'_valid']=p.is_file() and p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&7
 if d[name+'_valid']:
  cfg=json.loads(p.read_bytes())
  d[name+'_login']=cfg.get('deployment_profile')=='LOGIN_ONLY'
  d[name+'_init']='initialization_mode' in cfg
  d[name+'_geo']=any(k in cfg for k in ['geo_trial','geo_search'])
db=P('/var/lib/xuanjun-customer-center/center.sqlite')
d['dbMB']=db.stat().st_size//1048576
c=sqlite3.connect(db.as_uri()+'?mode=ro',uri=True,timeout=5)
c.execute('pragma query_only=ON')
a=c.execute("select v from settings where k='ecosystem_founder_v1'").fetchall()
d['identity_match']=False
if len(a)==1:
 item=json.loads(a[0][0])
 d['identity_match']=type(item.get('version')) is int and item['version']==1 and item.get('active') is True and c.execute("select count(*) from accounts where id=? and verified=1",(item['user_id'],)).fetchone()[0]==1
d['already_linked']=c.execute("select count(*) from settings where k='geo_trial'").fetchone()[0]>0
c.close()
fd=os.open('/tmp/xj-sh-capacity-geoelig-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY