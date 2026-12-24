#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import subprocess
from pathlib import Path

root=Path('/var/lib/xj-enterprise-wechat-intake/recipient/7abbbc948b86c76a20b1099000d1f69268ba2bda5673a53e0fd81d1dc9873092')
names=('enterprise-wechat-transfer.json','enterprise-wechat-transfer-signing-key.pem',
       'enterprise-wechat-transfer-public-key.pem','enterprise-wechat-transfer-api-v3.key')
check="""import os,sys
from pathlib import Path
from cryptography.hazmat.primitives import hashes,serialization
from cryptography.hazmat.primitives.asymmetric import padding,rsa
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts.enterprise_native_transport import load_merchant_transfer_transport
root=Path(os.environ['CREDENTIALS_DIRECTORY'])
transport=load_merchant_transfer_transport(root)
assert transport._mchid=='1011288027'
message=b'XJ enterprise 8027 local credential mount verification'
signature=transport._private.sign(message,padding.PKCS1v15(),hashes.SHA256())
transport._private.public_key().verify(signature,message,padding.PKCS1v15(),hashes.SHA256())
platform=serialization.load_pem_public_key(transport._public)
assert isinstance(platform,rsa.RSAPublicKey) and platform.key_size>=2048
assert len((root/'enterprise-wechat-transfer-api-v3.key').read_bytes())==32
"""
subprocess.run(['/usr/bin/systemd-run','--wait','--collect','--quiet',
                '--unit=xj-qa01-withdraw-8027-key-reuse','--property=User=xuanjun-customer',
                '--property=NoNewPrivileges=yes','--property=PrivateNetwork=yes',
                *['--property=LoadCredential='+name+':'+str(root/name) for name in names],
                '/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','-c',check],
               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=25,check=True)
print('ENTERPRISE_8027_DEPLOYED_ADAPTER_CREDENTIALS_REUSABLE')
PY
