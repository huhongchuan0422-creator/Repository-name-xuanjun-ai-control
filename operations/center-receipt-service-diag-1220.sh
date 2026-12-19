#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
r=P('/usr/local/lib/xuanjun-customer-center')
d={'root':r.is_dir() and r.resolve()==r,'lock':P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').is_file()}
for unit in ('center.service','delivery.service','delivery.timer'):
 d[unit]=subprocess.call(['systemctl','is-active','--quiet','xuanjun-customer-'+unit])==0
import sqlite3,time
p=P('/var/lib/xuanjun-customer-center/center.sqlite')
assert p.is_file() and p.resolve()==p
db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=3)
db.execute('pragma query_only=1')
db.execute('begin')
now=int(time.time())
d['sample']=now
stamp=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/otp6-transaction.log')
cut=int(next(line.split()[0] for line in stamp.read_text().splitlines() if line.endswith('CHECKED')))
since=max(cut,1797697200)
d['cut']=cut;d['since']=since
import sys,re
sys.path.insert(0,str(r))
d['outcome']='NO_MATCH'
row=db.execute("select a.provider,a.account_id,a.provider_ref from mail_provider_attempts a join outbox o on a.message_key='outbox:'||o.id where o.kind='VERIFY' and o.at>=? and o.at<=? and a.outcome='ACCEPTED' order by o.at desc limit 1",(since,1797697526)).fetchone()
try:
 if row:
  provider,account,ref=row
  from scripts.pr122_customer_ops import CONFIG,load_config
  from scripts.community_mini_host_config import load_protected
  from scripts.community_mail_delivery import optional_mail_configuration,ProviderHTTPTransport
  d['outcome']='CONFIG'
  path=load_config(CONFIG)['mail_provider_config']
  d['outcome']='SERVICE_CONFIG'
  rd,wr=os.pipe()
  pid=os.fork()
  if pid:
   os.close(wr)
   payload=os.read(rd,512)
   os.waitpid(pid,0)
   vals=json.loads(payload)
   d.update(vals)
   raise StopIteration()
  os.close(rd)
  account_info=pwd.getpwnam('xuanjun-customer')
  d['outcome']='RUN_AS_SERVICE'
  os.chdir(r)
  os.umask(0o077);os.setgroups([]);os.setgid(account_info.pw_gid);os.setuid(account_info.pw_uid)
  d['outcome']='LOAD_PROTECTED'
  cfg=load_protected(path)
  d['outcome']='RECEIPT_CLIENT'
  bindings,transports=optional_mail_configuration(cfg)
  tr=transports.get((provider,account)) or transports.get(provider)
  d['outcome']='NO_PROVIDER_READ'
  if isinstance(tr,ProviderHTTPTransport) and provider=='Resend' and re.fullmatch('[a-zA-Z0-9-]{1,100}',ref or ''):
   d['outcome']='GET_UNAVAILABLE'
   body=tr._call('GET','/emails/'+ref)
   val=body.get('last_event') or body.get('status')
   if val in ('delivered','sent','queued','bounced','failed','suppressed','complained','delivery_delayed','opened','clicked'):d['outcome']=val
   else:d['outcome']='UNCONFIRMED'
except StopIteration:pass
except Exception as exc:
 d['error']=type(exc).__name__
 if str(exc) in ('PRIVATE_HOST_CONFIG_PARENT_REQUIRED','PRIVATE_HOST_CONFIG_FILE_REQUIRED','PROTECTED_HOST_CONFIG_UNREADABLE','PRIVATE_HOST_CONFIG_CHANGED'):d['error']=str(exc)
 if isinstance(exc,PermissionError) and exc.errno:d['error']='ERRNO_'+str(exc.errno)
 if getattr(exc,'code',None) in (401,403,404,429):d['http']=exc.code
if 'pid' in locals() and pid==0:
 os.write(wr,json.dumps({k:v for k,v in d.items() if k in ('outcome','error','http')}).encode())
 os._exit(0)
db.close()
fd=os.open('/tmp/xj-sh-capacity-otpdelivery3-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY