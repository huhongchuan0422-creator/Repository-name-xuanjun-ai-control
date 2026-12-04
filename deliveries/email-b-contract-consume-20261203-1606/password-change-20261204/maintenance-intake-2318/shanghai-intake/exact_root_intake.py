from pathlib import Path
import subprocess,json,hashlib,base64,datetime
E=Path(__file__).resolve().parent;D=E/'exact-root-2337';D.mkdir(mode=0o700,exist_ok=False)
remote=r'''import os,json,hashlib,base64,stat
from pathlib import Path
root=Path('/var/lib/email-crm-installation-d38cbb2c-20261130-0105/customer-center');r={'host_matches_original':os.uname().nodename=='iZvt5t8tlrm8oiZ','exact_root':str(root),'files':{},'deploy_entry_names':[]}
if not r['host_matches_original']:print(json.dumps(r));raise SystemExit(0)
names=['CUSTOMER_MANIFEST.json','boot.py','scripts/pr122_customer_core.py','scripts/pr122_customer_http.py','deploy/pr122-customer-center/ui/app.js','deploy/pr122-customer-center/ui/index.html','scripts/community_mail_delivery.py']
for name in names:
 p=root/name
 try:
  data=p.read_bytes();s=p.stat();r['files'][name]={'state':'PRESENT','sha256':hashlib.sha256(data).hexdigest(),'bytes':len(data),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'gid':s.st_gid,'nonsecret_base64':base64.b64encode(data).decode()}
 except OSError as e:r['files'][name]={'state':'READ_ERROR','error_type':type(e).__name__,'errno':e.errno}
p=root/'deploy'
try:
 for x in p.iterdir():
  if x.is_dir():r['deploy_entry_names'].append({'name':x.name,'type':'directory'})
  elif x.is_file() and x.suffix in ['.service','.socket','.timer','.conf','.md','.py','.sh']:r['deploy_entry_names'].append({'name':x.name,'type':'code_or_deployment_contract'})
except OSError as e:r['deploy_error']={'type':type(e).__name__,'errno':e.errno}
print(json.dumps(r))
'''
connector='/home/xuanjun_dev/.openclaw/workspace-platform-engineer/deliveries/crm-authoritative-connector-handoff-20261123/ssh-readonly-check.py';r=subprocess.run(['python3','-B',connector],input=remote,stdout=subprocess.PIPE,stderr=subprocess.PIPE,universal_newlines=True,timeout=35);o={'at':datetime.datetime.now().astimezone().isoformat(),'operation_id':'AA281-SHANGHAI-CUSTOMER-READONLY-20261204-2321','connector_exit':r.returncode,'stderr_present':bool(r.stderr),'runtime_secrets_read':False}
for l in r.stdout.splitlines():
 if l.startswith('SSH_EXIT'):o['transport']=l
 if l.startswith('{'):
  p=json.loads(l)
  for name,row in p.get('files',{}).items():
   encoded=row.pop('nonsecret_base64',None)
   if encoded is not None:
    data=base64.b64decode(encoded);assert hashlib.sha256(data).hexdigest()==row['sha256'];dest=D/'before'/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(data);row['frozen_ref']=str(dest.resolve())
  o['projection']=p
(D/'EXACT-ROOT-RECEIPT.json').write_text(json.dumps(o,indent=2));print(json.dumps(o,indent=2))
