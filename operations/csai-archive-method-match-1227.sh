#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,pathlib
m={"append": "9a02fdf8925a9810caac8a0f7f28d9c61d031ad5251cd76e898edd924a0cb518", "verify": "d331f276876a10a7803e0a2a1d20e73d3789719743a56c2f8540a4b877358a8a", "authorized_records": "93393c04c09d2d251e97dacc4d1efba142c1abef1bb1df06d530e6a171a85b15"}
v=0
for i,(key,h) in enumerate(m.items()):
 n,name='evidence',key
 b=pathlib.Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_'+n+'.py').read_text()
 fs=[f for f in ast.walk(ast.parse(b)) if isinstance(f,ast.FunctionDef) and f.name==name]
 if len(fs)==1 and hashlib.sha256(ast.get_source_segment(b,fs[0]).encode()).hexdigest()==h:v|=1<<i
raise SystemExit(80+v)
PY