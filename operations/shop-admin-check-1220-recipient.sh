#!/bin/bash
set -eu
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import os,hashlib,base64,json,stat
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives import serialization as ser
base=Path('/var/lib/xj-owner-transfer-shop-admin-check-1220')
if os.geteuid()!=0 or base.parent.resolve()!=base.parent:raise SystemExit(10)
base.mkdir(mode=0o700,exist_ok=False)
if base.resolve()!=base or base.stat().st_uid!=0 or base.stat().st_mode&0o077:raise SystemExit(11)
if (base/'complete').exists():raise SystemExit(12)
keyfile=base/'ephemeral.pem'
if not keyfile.exists():
    private=rsa.generate_private_key(public_exponent=65537,key_size=3072)
    raw=private.private_bytes(ser.Encoding.PEM,ser.PrivateFormat.PKCS8,ser.NoEncryption())
    with keyfile.open('xb') as file:
        file.write(raw);file.flush();os.fsync(file.fileno())
if keyfile.resolve()!=keyfile or keyfile.stat().st_uid!=0 or keyfile.stat().st_mode&0o077:raise SystemExit(13)
pub=ser.load_pem_private_key(keyfile.read_bytes(),None).public_key().public_bytes(ser.Encoding.DER,ser.PublicFormat.SubjectPublicKeyInfo)
report={'stage':'checked','state':'recipient_ready','current':hashlib.sha256(pub).hexdigest(),
        'status':{'public_der':base64.b64encode(pub).decode()}}
fd=os.open('/tmp/pr122-locale21-shop-admin-check-1220-recipient.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as f:
    f.write(json.dumps(report)+'\n')
    os.fchmod(f.fileno(),0o644)
PY
