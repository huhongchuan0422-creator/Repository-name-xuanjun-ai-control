#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xuanjun-customer-center.service
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import os,sqlite3,hashlib,stat,pwd,base64,subprocess,fcntl
from pathlib import Path
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding,PrivateFormat,PublicFormat,NoEncryption
def need(check,n):
 if not check:raise SystemExit(n)
need(os.geteuid()==0,41)
root=Path('/etc/xuanjun-report-qa01')
need(root.resolve()==root,42)
db=Path('/var/lib/xuanjun-customer-center/center.sqlite')
need(db.resolve()==db and db.is_file(),43)
# The service account performs the read, without returning private account data.
query="""import sqlite3,hashlib
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
rows=db.execute("SELECT a.id,o.id FROM accounts a JOIN enterprise_account_links l ON a.id=l.account JOIN enterprise_members m ON m.id=l.member JOIN enterprise_orgs o ON m.org=o.id WHERE a.verified=1 AND m.enabled=1 AND m.role='admin' AND o.name=?",('玄钧客户端联调测试企业 01',)).fetchall()
if len(rows)!=1 or hashlib.sha256(rows[0][0].encode()).hexdigest()!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':raise SystemExit(44)
print(hashlib.sha256(('xj-report-v1:'+rows[0][1]).encode()).hexdigest())
"""
r=subprocess.run(['runuser','-u','xuanjun-customer','--','/usr/bin/python3','-IB','-c',query],capture_output=True)
need(r.returncode==0 and len(r.stdout.strip())==64,44)
pin=r.stdout.strip()
root.mkdir(mode=0o700,exist_ok=True)
need(root.stat().st_uid==0 and stat.S_IMODE(root.stat().st_mode)==0o700,45)
fcntl.flock(os.open(root,os.O_RDONLY|os.O_DIRECTORY),fcntl.LOCK_EX)
def ensure(p,data):
 if not p.exists():
  with open(p,'xb') as f:f.write(data);f.flush();os.fsync(f.fileno())
 need(p.resolve()==p and p.is_file() and p.stat().st_uid==0 and p.stat().st_nlink==1 and stat.S_IMODE(p.stat().st_mode)==0o600,46)
ensure(root/'tenant.sha256',pin)
need((root/'tenant.sha256').read_bytes()==pin,47)
keyfile=root/'report.key'
if not keyfile.exists():
 k=Ed25519PrivateKey.generate()
 ensure(keyfile,k.private_bytes(Encoding.Raw,PrivateFormat.Raw,NoEncryption()))
else:ensure(keyfile,b'')
k=Ed25519PrivateKey.from_private_bytes(keyfile.read_bytes())
pub=k.public_key().public_bytes(Encoding.Raw,PublicFormat.Raw)
k.public_key().verify(k.sign(b'xj-report-qa01-local-selftest'),b'xj-report-qa01-local-selftest')
p=Path('/srv/xj-shanghai-publish/cloud-exports/xj-report-qa01.pub')
need(p.resolve()==p and p.parent.is_dir(),48)
if not p.exists():
 with open(p,'xb') as f:f.write(pub)
 os.chown(p,0,pwd.getpwuid(988).pw_gid)
 os.chmod(p,0o640)
need(p.stat().st_uid==0 and p.stat().st_nlink==1 and p.read_bytes()==pub,49)
PY