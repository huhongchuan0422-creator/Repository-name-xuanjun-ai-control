#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
r=P('/usr/local/lib/xuanjun-customer-center')
import sqlite3,time,re,stat
etc=P('/etc/xuanjun-customer-center')
data=P('/var/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/geo-site-v2-cf6b215bbc78de4c')
def info(unit,field):
 return subprocess.check_output(['systemctl','show','--property='+field,'--value','xuanjun-customer-'+unit]).strip()
def go():
 state=json.loads((stage/'transaction.json').read_bytes())
 assert state['phase']=='ACTIVE'
 d={'active':True}
 db=sqlite3.connect((data/'center.sqlite').as_uri()+'?mode=ro',uri=True,timeout=5)
 db.execute('PRAGMA query_only=ON')
 db.execute('BEGIN')
 linked=json.loads(db.execute("select v from settings where k='ecosystem_founder_v1'").fetchone()[0])
 uid=linked['user_id']
 assert linked['active'] is True and db.execute('SELECT 1 FROM accounts WHERE verified=1 and id=?',(uid,)).fetchone()
 for name in ('config','runtime'):
  cfg=json.loads((etc/(name+'.json')).read_bytes())
  d[name]=cfg['deployment_profile']=='ACCOUNT_GEO_TRIAL_V1' and cfg['geo_trial']=={'enabled':True,'owner_id':uid} and set(cfg['providers'])=={'smtp'} and 'initialization_mode' not in cfg
 trial='geo-site-'+sha(('xuanjunai.xin/geo/'+uid).encode())[:24]
 d['no_inserted_order']=not db.execute('select 1 from projects where id=?',(trial,)).fetchone()
 d['coupon_integrity']=db.execute("select count(*) from web23_voucher v join web23_voucher_owner o on o.account=v.account join audit a on v.event='EMAIL_VERIFIED:'||a.sha and a.actor=o.account where v.expires=o.at+7776000").fetchone()[0]>=3
 d['geo_schema']=bool(db.execute("SELECT 1 FROM sqlite_master WHERE type='table' and name='geo_site_checks'").fetchone())
 db.close()
 d['tree']=all(sha((r/row['path']).read_bytes())==row['sha256'] for row in json.loads((r/'CUSTOMER_MANIFEST.json').read_bytes())['files'])
 d['live']=all(info(name,'ActiveState')==b'active' for name in ('center.service','delivery.timer','geo.socket'))
 d['worker_isolated']=info("geo.service","DynamicUser")==b"yes" and not info("geo.service","DropInPaths")
 ident=subprocess.check_output(['busctl','call','org.freedesktop.systemd1','/org/freedesktop/systemd1','org.freedesktop.systemd1.Manager','GetUnit','s','xuanjun-customer-geo.service']).decode().strip().split('"')[1]
 d['no_credentials']=subprocess.check_output(['busctl','get-property','org.freedesktop.systemd1',ident,'org.freedesktop.systemd1.Service','LoadCredential']).strip()==b'a(ss) 0'
 d['delivery_ok']=info('delivery.service','Result')==b'success'
 d['reader']=sha(P('/usr/local/libexec/xuanjun-geo-reader.py').read_bytes())=='8910ad149af5fc0b41639abe2e0b3066877afa38feab41b107e149e479585f56'
 d['bridge']=sha(P('/usr/local/libexec/crm1533-credential-mail.py').read_bytes())=='e5ef55a3c6decf75006199abf1b95717cb398dce375eea76163bce6fca0ca1e2'
 d['worker_ok']=info('geo.service','Result')==b'success'
 d['backup']=(stage/'center-before.sqlite').is_file()
 return d
try:d=go()
except Exception as exc:d={'error':type(exc).__name__}
fd=os.open('/tmp/xj-sh-capacity-georead2-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
assert d and 'error' not in d and all(d.values())
PY
