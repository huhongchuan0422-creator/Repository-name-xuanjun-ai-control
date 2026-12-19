#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,stat,sqlite3,json,pwd,hashlib,re,fcntl
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/geo-site-v2-cf6b215bbc78de4c')
config=P('/etc/xuanjun-customer-center')
def need(x):
 if not x:raise ValueError()
def sha(x):return hashlib.sha256(x).hexdigest()
def raw(p):
 need(p.is_file() and p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&0o022)
 return p.read_bytes()
def aggregate(db,uid):
 need(re.fullmatch('u_[a-f0-9]{24}',uid))
 pid='geo-site-'+sha(('xuanjunai.xin/geo/'+uid).encode())[:24]
 def has(query,*params):return db.execute(query,params).fetchone() is not None
 need(has('SELECT 1 FROM accounts WHERE verified=1 AND id=?',uid))
 need(not has('SELECT 1 FROM projects WHERE id=?',pid))
 need(not has('SELECT 1 FROM geo_authority WHERE project=?',pid))
 # Never load a payload, prompt, source reference, account field or encrypted answer.
 saved=has("""SELECT 1 FROM geo_brand b JOIN geo_site_checks c
 ON c.project=b.project AND c.revision=b.revision
 WHERE b.project=? AND b.revision>0 AND c.actor=? AND EXISTS (
 SELECT 1 FROM audit a JOIN geo_commands g
 ON g.project=a.project AND g.actor=a.actor AND g.request_id=a.object_id
 WHERE a.project=b.project AND a.actor=c.actor AND a.event='GEO_BRAND_SAVED'
 AND g.state='SUCCEEDED')""",pid,uid)
 check=db.execute("""SELECT c.state FROM geo_site_checks c JOIN geo_brand b
 ON c.project=b.project AND c.revision=b.revision WHERE c.project=? AND c.actor=?""",(pid,uid)).fetchone()
 present=has('SELECT 1 FROM geo_brand WHERE project=?',pid)
 need(not present or saved)
 state=check[0] if check else 'NONE'
 need(state in ('NONE','QUEUED','RUNNING','READY','FAILED'))
 need(saved==(state!='NONE'))
 observed=has('SELECT 1 FROM geo_observations WHERE project=? AND actor=? LIMIT 1',pid,uid)
 repeated=has("""SELECT 1 FROM geo_observations WHERE project=? AND actor=?
 GROUP BY question_id HAVING count(*)>=2 LIMIT 1""",pid,uid)
 return dict(scope_verified=True,brand_saved=saved,check_state=state,has_observation=observed,
             repeated_question_id=repeated,same_conditions_verified=False)
def read():
 need(os.geteuid()==0)
 lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
 fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
 state=json.loads(raw(stage/'transaction.json'))
 need(state['phase']=='ACTIVE' and state['package']=='cf6b215bbc78de4c991bc45feaa43cb9bca79af401b5aef2d35c60b6bc5131be')
 plan=raw(stage/'plan.json')
 need(sha(plan)==state['plan'])
 need(sha(raw(root/'scripts/pr122_customer_geo.py'))=='3119659dd6d0cd9cd15ae0f59e680722b2e1cc24b6667a676d08af939f8933e6')
 for k in ['config.json','runtime.json']:
  b=raw(config/k)
  need(sha(b)==json.loads(plan)[k]['new'])
  cfg=json.loads(b)
  need(cfg['deployment_profile']=='ACCOUNT_GEO_TRIAL_V1' and cfg['geo_trial']['enabled'] is True and set(cfg['providers'])=={'smtp'})
  if k=='config.json':uid=cfg['geo_trial']['owner_id']
  else:need(uid==cfg['geo_trial']['owner_id'])
  del b,cfg
 file=P('/var/lib/xuanjun-customer-center/center.sqlite')
 need(file.resolve()==file and file.is_file() and file.stat().st_uid==pwd.getpwnam('xuanjun-customer').pw_uid)
 db=sqlite3.connect(file.as_uri()+'?mode=ro',uri=True,timeout=4)
 try:
  db.execute('PRAGMA query_only=ON')
  db.execute('BEGIN')
  return aggregate(db,uid)
 finally:db.close()
try:
 result=read()
except Exception:
 result=dict(scope_verified=False)
fd=os.open('/tmp/xj-sh-capacity-geosavedv2-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as stream:
 json.dump(result,stream);stream.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
if not result['scope_verified']:raise SystemExit(1)
print('GEO_SITE_READBACK_OK')
PY
