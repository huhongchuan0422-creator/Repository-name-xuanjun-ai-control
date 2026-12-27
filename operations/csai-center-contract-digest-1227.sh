#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,pathlib,ast
d=pathlib.Path('/usr/local/lib/xuanjun-customer-center/scripts')
v=0
for i,(n,h) in enumerate(zip(('core','http','providers'),('4494933bd2a31d2c4898c7233ad9c59c9e66fc7efc327e9fc7d6286a9077add3','650006d72b5e04e243fe1da06fd1e3239e90afe84afe3b347cd5d4bd5ab55ce3','0bef5c4a58c1df563e5662f11d516057fbd22e322066c86c8b75f78beb698d81'))):
 b=(d/('pr122_customer_'+n+'.py')).read_bytes()
 if hashlib.sha256(b).hexdigest()==h:v|=1<<i
 a=ast.parse(b)
 names={x.name for x in ast.walk(a) if isinstance(x,ast.FunctionDef)}
 if [{'channel_event','message'},{'webmessage'},{'telegram','feishu'}][i]<=names:v|=8<<i
 if n=='http' and all(x in b for x in (b'app.providers.telegram(',b'app.providers.feishu(',b'center.channel_event(',b'ai_reply(')):v|=64
raise SystemExit(70+v)
PY