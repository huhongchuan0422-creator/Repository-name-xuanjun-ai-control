#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,pathlib
m={"core.decrypt": "d3cfd225abbd3be4788b76996fc0be42f0d00ccc29f250e7a1345e2d62709e98", "core.tx": "71923954d5022fa161eadccfe227f79ae5fe23cc6f482eaf58b947e6ab6df943", "core.project": "a0efe5de9b7fb4f21a59d9c2b609d98231ae6e9a549f92ff583c05bc069c723d", "providers.drain_message": "468b001886e6c1c164414d0c525088860cfa46fd5df7110847420280da22a586", "evidence.verify": "d331f276876a10a7803e0a2a1d20e73d3789719743a56c2f8540a4b877358a8a", "evidence.authorized_records": "93393c04c09d2d251e97dacc4d1efba142c1abef1bb1df06d530e6a171a85b15"}
v=0
for i,(key,h) in enumerate(m.items()):
 n,name=key.split('.')
 b=pathlib.Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_'+n+'.py').read_text()
 fs=[f for f in ast.walk(ast.parse(b)) if isinstance(f,ast.FunctionDef) and f.name==name]
 if len(fs)==1 and hashlib.sha256(ast.get_source_segment(b,fs[0]).encode()).hexdigest()==h:v|=1<<i
raise SystemExit(80+v)
PY