#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,json,pathlib
root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
def sha(x):return hashlib.sha256(x).hexdigest()
if manifest.resolve()!=manifest or not manifest.is_file():raise SystemExit(20)
paths=['c7d3102471efb8b8a3de3e3590270eb8065d363c82a9ca7ec066fea21e3a7f37', 'c6ecde225286ec0c00bf38e55cd0cdaa3c802541b29ebc5ddf7579bf4111b836', 'cc7cd57729c03547aee9d08cd2f376af4563aa923a23a62cae75da8a4159cf7b', '578d4dc54957fb3f9fdb0289eba14bee74570a2ec1d5f1cffe4ce2cab7c97eb3']
pins={'67e5f151215160429e84c87dea2684af1d6db463f9e2a2682180c248bddf68db': '2d3d00dcb2cf5e8ec1812191b5d8fd9a68566ea37a5b5de31451e658e916e8b1', '74d83a8e432e89462eea5a218a935b0b35965cc39628c90e654f5adb81b221ae': 'b8cb35907953042b513522f55f380f92576bf2d8c2563c2b6f3762752ea23c5e', '784db6843ffd547e4620c26d3102587ad599929066a6721362149910e59c119f': '6e0469f4614f9d4eae47d3e8f69bc9efaa0327d70ee4a69c3f69fd6153c2d7e8', '0ca1b676c2e32f607110e57292dae80b7100955b09d96e42ee85154938efc0a1': 'a9468fa8db6a079923c5a68af970681f10903293a5981b01cd7ccb67b4b34364'}
entries={sha(r['path'].encode()):r for r in json.loads(manifest.read_bytes())['files']}
missing=0
for i,key in enumerate(paths):
    r=entries.get(key)
    if not r:
        missing|=1<<i
        continue
    p=root/r['path']
    if p.resolve()!=p or p.parent!=root/'scripts' or not p.is_file():raise SystemExit(21)
    data=p.read_bytes()
    if sha(data)!=r['sha256'] or len(data)!=r['size']:raise SystemExit(22)
    if i==0:
        exact=sha(data)=='3365311d5297634588611d2955dd65602f6eadf05d14c0e5c2d9d1a2b461884e'
        found={sha(n.name.encode()):sha(ast.get_source_segment(data.decode(),n).encode())
               for n in ast.parse(data).body if isinstance(n,ast.FunctionDef) and sha(n.name.encode()) in pins}
if missing&1:raise SystemExit(40+missing)
if len(found)!=len(pins):raise SystemExit(60+sum(1<<i for i,k in enumerate(pins) if k not in found))
if found!=pins:raise SystemExit(80+sum(1<<i for i,k in enumerate(pins) if pins[k]!=found[k]))
if missing:raise SystemExit((110 if exact else 130)+missing)
if not exact:raise SystemExit(100)
PY
