#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os,pwd,hashlib,subprocess,json
root=P('/usr/local/lib/xuanjun-customer-center')
mf=json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
d={}
for row in mf['files']:
 path=root/row['path']
 if path.name in ['pr122_customer_http.py','pr122_customer_core.py','app.js','app.css','index.html'] and (path.parent==root/'scripts' or path.parent==root/'deploy/pr122-customer-center/ui'):
  assert path.resolve()==path
  data=path.read_bytes()
  assert hashlib.sha256(data).hexdigest()==row['sha256']
  d[path.name]=row['sha256']
  if path.name=='pr122_customer_http.py':
   d['trial_time']=b"collab_registered_at" in data
   d['name_present']=b"change_nickname" in data
pins={"deploy/pr122-customer-center/ui/app.js":["548fac7282f9df47c74ef33669d5e5b19635695a8d9a8c50f8cd7f208defca07","9693141190449ebfe1e22ac5ae5974151ca559a6f2f9b9a186090ecff4acef48"],"scripts/pr122_customer_core.py":["d48f68a7eb9fd809abc7eaba26308ea1804f719df57d3d1e7609ddb56f854dab","dcd591615e16ed4fbe5869621f14ec4235fd5d9849c6256e45726410cc70c895"],"scripts/pr122_customer_http.py":["b940291b807da7cfb738e63571f6463236bd25454cc860b91ef92396ba24623d","da9f4b9079b89edc4a916ca39fb6dc97ae0039aeef665e645c15e43e29b93c68"]}
for rel,pair in pins.items():assert d[P(rel).name]==pair[1]
for leaf in ['api/me','api/benefits','app.js']:
 r=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','10','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-w','%{http_code}','-H','X-XJ-Account-Tab: 1','-H','Sec-Fetch-Site: same-origin','-H','Sec-Fetch-Mode: cors','-H','Sec-Fetch-Dest: empty','https://xuanjunai.xin/customer/center/'+leaf],timeout=12)
 d['status_'+leaf.replace('/','_')]=int(r[-3:])
 if leaf=='app.js':assert r[-3:]==b'200' and hashlib.sha256(r[:-3]).hexdigest()==d['app.js']
 else:
  assert r[-3:] in [b'401',b'403'] and 'error' in json.loads(r[:-3]) and b'account_tab' not in r and b'user_id' not in r
d['checked']=True
import sqlite3
f=P('/var/lib/xuanjun-customer-center/center.sqlite')
assert f.is_file() and f.resolve()==f and f.stat().st_uid==pwd.getpwnam('xuanjun-customer').pw_uid
db=sqlite3.connect(f.as_uri()+'?mode=ro',uri=True,timeout=4)
try:
 db.execute('PRAGMA query_only=ON')
 db.execute('BEGIN')
 d['saas_prior_inactive']=bool(db.execute("""SELECT 1 FROM links WHERE active=0 AND channel IN
 ('COMMUNITY_SAAS_ORDER','COMMUNITY_SAAS_QUOTE','COMMUNITY_SAAS_FULFILLMENT') LIMIT 1""").fetchone())
finally:db.close()
for unit in ('center.service','delivery.timer','delivery.service'):
 d[unit]=subprocess.check_output(['systemctl','show','-p','ActiveState','--value','xuanjun-customer-'+unit]).decode().strip()
d['headroom']=os.statvfs('/var').f_bavail*os.statvfs('/var').f_frsize>64000000
fd=os.open('/tmp/xj-sh-capacity-orderpost1220-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY