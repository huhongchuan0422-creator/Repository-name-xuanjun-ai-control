#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
r=P('/usr/local/lib/xuanjun-customer-center')
import sqlite3,shutil,sys
d={}
etc=P('/etc/xuanjun-customer-center')
for name in ('config','runtime'):
 p=etc/(name+'.json')
 assert p.resolve()==p and p.stat().st_uid==0 and p.stat().st_mode&7==0
 cfg=json.loads(p.read_bytes())
 d[name+'_scope']=cfg.get('deployment_profile') if cfg.get('deployment_profile') in ('FULL','OFFICIAL_LOGIN_ONLY_V1','ACCOUNT_GEO_TRIAL_V1') else 'other'
 d[name+'_first']=cfg.get('initialization_mode')=='FIRST_LOGIN_ONLY_V1'
 d[name+'_canary_absent']=not any(k in cfg for k in ['geo_trial','geo_search'])
 d[name+'_single']=p.stat().st_nlink==1
 d[name+'_mode']=oct(p.stat().st_mode&0o777)
for unit in ['center.service','delivery.service','delivery.timer']:
 base='xuanjun-customer-'+unit
 state=subprocess.check_output(['systemctl','show','--property=ActiveState','--value',base]).decode().strip()
 d[unit]=state if state in ('active','inactive','failed','activating') else 'other'
 d[unit+'_dropin']=bool(subprocess.check_output(['systemctl','show','--property=DropInPaths','--value',base]).strip())
d['geo_units_absent']=all(subprocess.check_output(['systemctl','show','--property=LoadState','--value','xuanjun-customer-geo.'+x]).strip()==b'not-found' for x in ['service','timer'])
d['geo_data_absent']=not os.path.lexists('/var/lib/xuanjun-customer-center/geo-site-public-search.json')
d['py']=list(sys.version_info[:2])
d['venv']=subprocess.check_output(['/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','-c','import sys;print(sys.version_info[:2])']).decode().strip()
d['manifest']=sha((r/'CUSTOMER_MANIFEST.json').read_bytes())
fd=os.open('/tmp/xj-sh-capacity-geoprof-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY