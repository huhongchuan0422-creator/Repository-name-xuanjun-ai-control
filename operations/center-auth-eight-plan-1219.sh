#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import hashlib,json,zlib,base64,os
from pathlib import Path as P
raw=base64.b64decode(P('/var/lib/xj-cloud-release-intake/center-account-8-1219/changes.b64').read_bytes(),validate=True)
r=P('/usr/local/lib/xuanjun-customer-center')
t=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
def sha(b):return hashlib.sha256(b).hexdigest()
assert sha((r/'CUSTOMER_MANIFEST.json').read_bytes())=='9edcc6c63b3f421b3230e29e18e69ed1773f49e9267b2cc60bb47bd28f532695'
assert t.parent.resolve()==t.parent and t.parent.stat().st_uid==0
assert t.resolve()==t and t.stat().st_uid==0 and not t.stat().st_mode&0o077
for name,(before,after,delta) in json.loads(zlib.decompress(raw)).items():
 assert name in ('app.js','index.html','app.css')
 src=(r/'deploy/pr122-customer-center/ui'/name).read_bytes()
 assert sha(src)==before
 text=src.decode()
 for i,j,v in delta:text=text[:i]+v+text[j:]
 b=text.encode()
 assert sha(b)==after
 (t/name).write_bytes(b)
a=(r/'scripts/pr122_customer_core.py').read_bytes()
assert sha(a)=='4494933bd2a31d2c4898c7233ad9c59c9e66fc7efc327e9fc7d6286a9077add3'
a=a.replace(b'12<=len(p)<=128',b'8<=len(p)<=128').replace(b'PASSWORD_12_TO_128',b'PASSWORD_8_TO_128')
assert sha(a)=='3f597819b57488c991d4b952804533dda5b00023a689f8611466f76029f77e46'
compile(a,'core','exec')
import ast
method=next(m for cls in ast.parse(a).body if isinstance(cls,ast.ClassDef) and cls.name=='Center' for m in cls.body if isinstance(m,ast.FunctionDef) and m.name=='password')
exec(compile(ast.Module(body=[method],type_ignores=[]),'test','exec'))
for n in (7,8,12,128,129):
 try:assert len(password(None,'x'*n,b'test-only-123456'))==32 and 8<=n<=128
 except ValueError:assert n in (7,129)
(t/'pr122_customer_core.py').write_bytes(a)
PY