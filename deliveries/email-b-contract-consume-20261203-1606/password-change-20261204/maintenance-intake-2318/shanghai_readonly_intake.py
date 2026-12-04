from pathlib import Path
import subprocess,json,hashlib,base64,datetime
E=Path(__file__).resolve().parent;D=E/'shanghai-intake';D.mkdir(mode=0o700,exist_ok=False)
remote=r'''import os,json,hashlib,stat,pwd,subprocess,base64
from pathlib import Path
r={'original_host_matches':os.uname().nodename=='iZvt5t8tlrm8oiZ','identity_changed':False,'configuration_secret_or_db_read':False}
if not r['original_host_matches']:print(json.dumps(r));raise SystemExit(0)
code=Path('/usr/local/lib/xuanjun-customer-center');r['code_ref']=str(code);r['public_files']={}
for n in ['scripts/pr122_customer_core.py','scripts/pr122_customer_http.py','deploy/pr122-customer-center/ui/app.js','deploy/pr122-customer-center/ui/index.html']:
 p=code/n
 try:b=p.read_bytes();r['public_files'][n]={'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b)}
 except OSError as e:r['public_files'][n]={'error_type':type(e).__name__,'errno':e.errno}
p=code/'CUSTOMER_MANIFEST.json'
try:
 b=p.read_bytes();m=json.loads(b);r['manifest_sha256']=hashlib.sha256(b).hexdigest();r['manifest_version_projection']={}
 for k in ['commit','source_commit','result_commit','release_commit','version']:
  v=m.get(k)
  if isinstance(v,str) and len(v) in (8,40,64) and all(c in '0123456789abcdef' for c in v.lower()):r['manifest_version_projection'][k]=v
except OSError as e:r['manifest_error']={'type':type(e).__name__,'errno':e.errno}
except Exception as e:r['manifest_error']={'type':type(e).__name__}
p=Path('/var/tmp/aliyun-customer-overlay.NKL2QR4e/shanghai-directmail.patch')
try:
 b=p.read_bytes();r['patch_sha256']=hashlib.sha256(b).hexdigest();r['patch_bytes']=len(b)
 if r['patch_sha256']=='8ab8d4299d928d4b6ccc1f7b255d185f87951c5eb82a5d5517dfc7bf5d08ec53':r['nonsecret_patch_base64']=base64.b64encode(b).decode()
except OSError as e:r['patch_error']={'type':type(e).__name__,'errno':e.errno,'exact_path':str(p)}
p=Path('/run/xuanjun-customer-api/http.sock')
try:s=p.lstat();r['customer_socket']={'present':True,'is_socket':stat.S_ISSOCK(s.st_mode),'uid':s.st_uid,'gid':s.st_gid,'mode':oct(stat.S_IMODE(s.st_mode))}
except OSError as e:r['customer_socket']={'present':False,'errno':e.errno}
r['unit_projection']=subprocess.check_output(['systemctl','show','xuanjun-customer-center.service','-p','Id','-p','LoadState','-p','ActiveState','-p','User','-p','MainPID']).decode().splitlines()
print(json.dumps(r))
'''
connector='/home/xuanjun_dev/.openclaw/workspace-platform-engineer/deliveries/crm-authoritative-connector-handoff-20261123/ssh-readonly-check.py'
s={'at':datetime.datetime.now().astimezone().isoformat(),'original_connector_ref':connector,'remote_action':'only original Shanghai public code/manifest exact patch/socket/unit metadata','network_scope':'existing original SSH maintenance transport only; no mail or provider auth','target':'Shanghai customer5f57d1ec, not UK/TC','mutations':False}
try:
 r=subprocess.run(['python3','-B',connector],input=remote,stdout=subprocess.PIPE,stderr=subprocess.PIPE,universal_newlines=True,timeout=35);s['connector_exit']=r.returncode;s['stderr_sha256']=hashlib.sha256(r.stderr.encode()).hexdigest() if r.stderr else None
 for l in r.stdout.splitlines():
  if l.startswith('SSH_EXIT'):s['ssh_exit']=l
  if l.startswith('{'):
   p=json.loads(l);encoded=p.pop('nonsecret_patch_base64',None)
   if encoded is not None:
    patch=base64.b64decode(encoded);assert hashlib.sha256(patch).hexdigest()=='8ab8d4299d928d4b6ccc1f7b255d185f87951c5eb82a5d5517dfc7bf5d08ec53';dst=D/'shanghai-directmail.patch';dst.write_bytes(patch);p['frozen_patch_ref']=str(dst.resolve())
   s['safe_projection']=p
 if r.returncode and 'FileNotFoundError' in r.stderr and '/proc/49786/cmdline' in r.stderr:s['first_error']={'phase':'original connector authentication selector reference','error_type':'FileNotFoundError','errno':2,'reference':'/proc/49786/cmdline','alternative_pid_or_connection_not_attempted':True}
 elif r.returncode:s['first_error']={'phase':'original connector','stderr_present':bool(r.stderr),'exact_sensitive_stderr_not_disclosed':True}
except subprocess.TimeoutExpired:s['first_error']={'phase':'original connector','error_type':'TimeoutExpired','no_alternative_connection_attempted':True}
(D/'READONLY-RECEIPT.json').write_text(json.dumps(s,indent=2));print(json.dumps(s,indent=2))
