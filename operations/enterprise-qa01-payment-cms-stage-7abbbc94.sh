#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,os,pwd,re,shutil,stat,subprocess,tempfile
from pathlib import Path

digest='7abbbc948b86c76a20b1099000d1f69268ba2bda5673a53e0fd81d1dc9873092'
root=Path('/var/lib/xj-enterprise-wechat-intake')
runner=pwd.getpwuid(988)
if runner.pw_name!='xj-shanghai-publish':raise SystemExit(41)
for path,uid,mode,kind in (
    (root,0,0o750,stat.S_ISDIR),(root/'recipient',0,0o700,stat.S_ISDIR),
    (root/'recipient/key.pem',0,0o600,stat.S_ISREG),(root/'recipient.pem',0,0o644,stat.S_ISREG),
    (root/'sealed',988,0o700,stat.S_ISDIR),
):
    info=path.lstat()
    if not kind(info.st_mode) or info.st_uid!=uid or stat.S_IMODE(info.st_mode)!=mode:raise SystemExit(42)
path=root/'sealed'/(digest+'.cms')
with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as handle:
    info=os.fstat(handle.fileno())
    if not stat.S_ISREG(info.st_mode) or info.st_uid!=988 or stat.S_IMODE(info.st_mode)!=0o600 or info.st_nlink!=1:raise SystemExit(43)
    capsule=handle.read(32769)
if not 256<=len(capsule)<=32768 or hashlib.sha256(capsule).hexdigest()!=digest:raise SystemExit(44)
raw=subprocess.run(['/usr/bin/openssl','cms','-decrypt','-binary','-inform','DER',
    '-recip',str(root/'recipient.pem'),'-inkey',str(root/'recipient/key.pem')],
    input=capsule,capture_output=True,check=True,timeout=15).stdout
roles=json.loads(raw)
if set(roles)!= {'native','transfer'}:raise SystemExit(45)
parent=root/'recipient'
destination=parent/digest
if destination.exists() or destination.is_symlink():raise SystemExit(46)
stage=Path(tempfile.mkdtemp(prefix='verified-',dir=parent))
names=[]
try:
    for role, merchant in (('native','1006993578'),('transfer','1011288027')):
        entry=roles[role]
        if (set(entry)!={'mchid','signing_key_pem','public_key_pem','public_key_id','certificate_serial','api_v3_key'}
                or entry['mchid']!=merchant
                or not re.fullmatch(r'[!-~]{32}',entry['api_v3_key'])
                or not re.fullmatch(r'PUB_KEY_ID_[A-Za-z0-9_]{1,100}',entry['public_key_id'])
                or not re.fullmatch(r'[0-9A-F]{1,64}',entry['certificate_serial'])):
            raise SystemExit(47)
        prefix='enterprise-wechat' if role=='native' else 'enterprise-wechat-transfer'
        values={
            'enterprise-wechat-'+role+'.json':json.dumps(dict(sp_mchid=merchant,merchant_serial=entry['certificate_serial'],
                    wechat_public_key_id=entry['public_key_id'])),
            prefix+'-signing-key.pem':entry['signing_key_pem'],
            prefix+'-public-key.pem':entry['public_key_pem'],
            prefix+'-api-v3.key':entry['api_v3_key'],
        }
        for name,value in values.items():
            with os.fdopen(os.open(stage/name,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600),'wb') as out:
                out.write(value.encode())
                out.flush()
                os.fsync(out.fileno())
            names.append(name)
    stage.rename(destination)
finally:
    if stage.exists():shutil.rmtree(stage)
# Exercise systemd delivery as the actual application identity without changing any running unit.
check = """import json,os,sys
from pathlib import Path
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
root=Path(os.environ['CREDENTIALS_DIRECTORY'])
for role,merchant in (('native','1006993578'),('transfer','1011288027')):
 p='enterprise-wechat' if role=='native' else 'enterprise-wechat-transfer'
 assert json.loads((root/('enterprise-wechat-'+role+'.json')).read_bytes())['sp_mchid']==merchant
 assert isinstance(serialization.load_pem_private_key((root/(p+'-signing-key.pem')).read_bytes(),None),rsa.RSAPrivateKey)
 assert isinstance(serialization.load_pem_public_key((root/(p+'-public-key.pem')).read_bytes()),rsa.RSAPublicKey)
 assert len((root/(p+'-api-v3.key')).read_bytes())==32
"""
subprocess.run(['/usr/bin/systemd-run','--wait','--collect','--quiet','--unit=xj-enterprise-wechat-credential-check-'+digest[:12],
    '--property=User=xuanjun-customer','--property=NoNewPrivileges=yes',
    *['--property=LoadCredential='+name+':'+str(destination/name) for name in names],
    '/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','-c',check],
    stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,timeout=30)
PY
