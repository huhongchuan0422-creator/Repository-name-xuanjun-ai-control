#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,io,tokenize,hashlib,pathlib,json,zipfile
def digest(raw):return hashlib.sha256(raw).hexdigest()
names=['67e5f151215160429e84c87dea2684af1d6db463f9e2a2682180c248bddf68db', '74d83a8e432e89462eea5a218a935b0b35965cc39628c90e654f5adb81b221ae', '784db6843ffd547e4620c26d3102587ad599929066a6721362149910e59c119f', '0ca1b676c2e32f607110e57292dae80b7100955b09d96e42ee85154938efc0a1']
pins={'74d83a8e432e89462eea5a218a935b0b35965cc39628c90e654f5adb81b221ae': 'cc87d82217d557bdcdde3a828ea03bbe846047c850378f688c2fedefca042b0c', '0ca1b676c2e32f607110e57292dae80b7100955b09d96e42ee85154938efc0a1': '732690990abf91686b2e42ff161eca6518e3d7bfadf01d30fe8d6460fdd402dc', '784db6843ffd547e4620c26d3102587ad599929066a6721362149910e59c119f': '220cbff5fe125104515dae0268562b7687096ac7c78eeb38876b4510dd9fb985', '67e5f151215160429e84c87dea2684af1d6db463f9e2a2682180c248bddf68db': '44a113ff94a90f56ac328737b244c6029cd294aa74524c80fbc98154cd98186c'}
def normalized(raw):
    tree=ast.parse(raw)
    def signature(node):
        part=ast.get_source_segment(raw.decode('utf-8-sig'),node)
        tokens=tokenize.generate_tokens(io.StringIO(part).readline)
        return digest(repr([(tokenize.tok_name[t.type],'' if t.type==tokenize.INDENT else t.string)
            for t in tokens if t.type not in (tokenize.COMMENT,tokenize.NL,tokenize.NEWLINE)]).encode())
    return {digest(n.name.encode()):signature(n) for n in tree.body
            if isinstance(n,ast.FunctionDef) and digest(n.name.encode()) in names}

root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
if manifest.resolve()!=manifest or not manifest.is_file():raise SystemExit(20)
items=[r for r in json.loads(manifest.read_bytes())['files'] if digest(r['path'].encode())=='c7d3102471efb8b8a3de3e3590270eb8065d363c82a9ca7ec066fea21e3a7f37']
if len(items)!=1:raise SystemExit(21)
path=root/items[0]['path']
if path.resolve()!=path or path.parent!=root/'scripts':raise SystemExit(22)
content=path.read_bytes()
if digest(content)!=items[0]['sha256']:raise SystemExit(23)
live=normalized(content)
if len(live)!=4:raise SystemExit(24)
delta=sum(1<<i for i,k in enumerate(names) if live[k]!=pins[k])
pin='7b3641bf4d8b91535bb372fd81bd845a84e40303f75dc43ac0ffa6371af97fa8'
archive=pathlib.Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
base=32
if archive.resolve()==archive and archive.is_file() and archive.stat().st_size<4000000:
    package=archive.read_bytes()
    if digest(package)!=pin:raise SystemExit(25)
    with zipfile.ZipFile(io.BytesIO(package)) as z:
        original=z.read(path.name)
    base=48 if normalized(original)==live else 64
    if original==content:base=80
raise SystemExit(base+delta)
PY
