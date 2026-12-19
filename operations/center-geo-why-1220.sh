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
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/geo-site-bcee9666118fd21b')
def info(unit,field):
 return subprocess.check_output(['systemctl','show','--property='+field,'--value','xuanjun-customer-'+unit]).strip()
d={}
state=json.loads((stage/'transaction.json').read_bytes())
phase=state['phase']
d['phase']=phase if phase in ('ACTIVE','APPLYING','PREPARED','RESTORING','ROLLED_BACK') else 'unknown'
d['snapshot']=(stage/'center-before.sqlite').exists()
d['manifest']=sha((r/'CUSTOMER_MANIFEST.json').read_bytes())
plan=json.loads((stage/'plan.json').read_bytes())
for target in ['old','new']:
 d[target]=all((sha(P(item['dst']).read_bytes()) if P(item['dst']).exists() else None)==item[target] for item in plan.values())
for unit in ['center.service','delivery.service','delivery.timer','geo.service','geo.timer']:
 d[unit]=info(unit,'ActiveState').decode()[:18]
 if unit.endswith('service'):
  d[unit+'result']=info(unit,'Result').decode()[:24]
  logs=subprocess.run(['journalctl','-u','xuanjun-customer-'+unit,'--since','-15 min','--no-pager','-o','cat','-n','1500'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL).stdout.decode(errors='replace')
  d[unit+'reasons']=sorted(set(re.findall(r'(?:RuntimeError|Denied|ValueError|AssertionError): ([A-Z_]{3,48})(?:\s|$)',logs)))[:12]
  d[unit+'line_no']=sorted(set(re.findall(r'File "(?:<string>|[^"]+/[^/"]+\.py)", line (\d+)',logs)))[:20]
  d[unit+'flags']=[x for x in ['deployment','manifest','drift','bootstrap','digest','digest mismatch','HASH','mismatch','profile','invalid','cannot import','permission denied','changed','missing','path','socket','mode','permission','module','untrusted','unexpected','moved','schema','configuration'] if x in logs.lower()]
  d[unit+'classes']=[k for k in ['PermissionError','KeyError','ValueError','Denied','ImportError','AttributeError','OSError','RuntimeError','TypeError','FileNotFoundError','OperationalError','ModuleNotFoundError','MANIFEST','HOLD','INVALID','Exception','DEPLOYMENT_PROFILE','AUTH_SCOPE','Missing','SyntaxError'] if k in logs]
  d[unit+'traces']=re.findall(r'(pr122_customer_[a-z_]+\.py|boot.py)", line (\d+)',logs)[-5:]
fd=os.open('/tmp/xj-sh-capacity-geowhy1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY