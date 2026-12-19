#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,os,stat,fcntl,re,subprocess,tempfile
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
site=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','12','https://xuanjunai.xin/zh-cn/marketplace/'],timeout=14)
assert sha(site)=='d27cdac96ff3b8482e230f9560f86c75db371f4e88fbd97a5750bee5d09b0509'
keys=sorted(re.findall(r'<article class="sku"[^>]*data-key="([^"]+)"',site.decode()))
assert len(set(keys))==len(keys)==13
data=dict(schemaVersion=1,revision=0,generatedAt='2026-12-19T17:21:58Z',items=[dict(key=k,sku=None,provider=None,prices=None,billingMode='custom',depends=[],listed=True,authors=[],checkoutEnabled=False,checkoutPath=None) for k in keys])
b=json.dumps(data,sort_keys=True,separators=(',',':')).encode()
assert sha(b)=='ab0a75ab7983b6dd426ab06682750d415c2428d61cf8b4d9e99d093a9f1c4aea'
base=Path('/var/lib/xuanjun-saas-catalog')
for p,mode in [(base,0o755),(base/'public',0o755),(base/'history',0o700)]:
 if not p.exists():
  p.mkdir(mode=mode)
  p.chmod(mode)
 st=p.lstat()
 assert stat.S_ISDIR(st.st_mode) and p.resolve()==p and st.st_uid==0 and not st.st_mode&0o022
with (base/'publish.lock').open('a') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX)
 for path,mode in [(base/'history'/'0.json',0o600),(base/'public'/'catalog.json',0o644)]:
  if path.exists():
   assert not path.is_symlink() and path.read_bytes()==b
   continue
  fd,name=tempfile.mkstemp(dir=path.parent)
  try:
   with os.fdopen(fd,'wb') as f:
    f.write(b);f.flush();os.fchmod(fd,mode);os.fsync(fd)
   os.link(name,path)
   assert path.read_bytes()==b
  finally:os.unlink(name)
PY
