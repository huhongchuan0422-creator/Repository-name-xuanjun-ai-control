#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,pathlib
m={"core.tx": "71923954d5022fa161eadccfe227f79ae5fe23cc6f482eaf58b947e6ab6df943", "core.message": "e0237d21e80c756ad48b5ecf0f8d49bb41393997e1c667d113126548ea23f446", "core.channel_event": "21195cf3a9ca689509b4d4d59f449e03fbfcc5745b28eb445b4a695a3a21b1d5", "core.confirm_link": "33dbf25ba6ff2879d2c758b9bd692bc64823d022eae8819f3d7820eed2b52a78", "http.webmessage": "033fa5ff648c6def42d218d48c712c880705d12fe6206f6b294cacfba0d31240"}
v=0
for i,(key,h) in enumerate(m.items()):
 n,name=key.split('.')
 b=pathlib.Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_'+n+'.py').read_text()
 fs=[f for f in ast.walk(ast.parse(b)) if isinstance(f,ast.FunctionDef) and f.name==name]
 if len(fs)==1 and hashlib.sha256(ast.get_source_segment(b,fs[0]).encode()).hexdigest()==h:v|=1<<i
raise SystemExit(80+v)
PY