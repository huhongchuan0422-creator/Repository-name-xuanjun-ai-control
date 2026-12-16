#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import hashlib, os, re, subprocess, tempfile
from pathlib import Path
from urllib.request import urlopen
root = Path('/opt/nhww/current/public').resolve(strict=True)
script = root / 'authority-interactions.js'
before = script.read_bytes()
source = before.decode('utf-8')
anchor = '   return \'<label class="check"'
assert source.count(anchor) == 1, 'Unexpected selector template'
source = source.replace(anchor, """   const available=options.length>0||nextAction(linked)===value;
   return '<label class="check" """.rstrip(), 1)
old = """value="'+value+'" '+(nextAction(linked)===value?'checked':'')+'>"""
assert source.count(old)==1
source = source.replace(old, """value="'+value+'" '+(nextAction(linked)===value?'checked':'')+' '+(available?'':'disabled')+'>""")
source = source.replace("""'+label+'</span></label>'+""", """'+label+(available?'':' <small style="color:var(--muted,#5d4b41)">无可用节点</small>')+'</span></label>'+""", 1)
source = re.sub(r"  status.textContent='没有可连接的[^\n]+", "  status.textContent='这次选择未生效，原连接已保留。';", source, count=1)
source = source.replace('min-height:44px;margin:0;padding:0;cursor:pointer','min-height:44px;margin:0;padding:0;cursor:pointer')
after = source.encode()
assert b'flex:0 0 18px' in after
tag = hashlib.sha256(after).hexdigest()[:16].encode()
pattern = rb'(src="authority-interactions\.js)(?:\?[^"]*)?"'
edits = {script: (before,after)}
for path in sorted(root.glob('*.html')):
    if path.is_symlink():
        continue
    original = path.read_bytes()
    updated = re.sub(pattern, lambda match: match[1]+b'?v=NHWW-'+tag+b'"', original)
    if updated != original:
        edits[path]=(original,updated)
assert root/'index.html' in edits, 'No public entry update'
def write(path,data):
    info=path.stat()
    fd,temp=tempfile.mkstemp(dir=root,suffix=path.suffix)
    try:
        with os.fdopen(fd,'wb') as f:
            f.write(data)
            os.fchown(f.fileno(),info.st_uid,info.st_gid)
            os.fchmod(f.fileno(),info.st_mode & 0o777)
        if path==script:
            subprocess.run(['node','--check',temp],check=True)
        os.replace(temp,path)
    finally:
        Path(temp).unlink(missing_ok=True)
backup=Path(tempfile.mkdtemp(prefix='nhww-next-node-ui-',dir='/var/tmp'))
for path,(original,_) in edits.items():
    (backup/path.name).write_bytes(original)
applied=[]
try:
    for path,(_,updated) in edits.items():
        write(path,updated)
        applied.append(path)
    base='https://xuanjunai.xin/nhww/'
    with urlopen(base+'?layout='+tag.decode(),timeout=15) as r:
        assert b'authority-interactions.js?v=NHWW-'+tag in r.read()
    with urlopen(base+'authority-interactions.js?v=NHWW-'+tag.decode(),timeout=15) as r:
        assert r.read()==after
except Exception:
    for path in reversed(applied):
        write(path,edits[path][0])
    raise
print('NHWW_LAYOUT_CACHE_AND_HINT_OK',tag.decode(),len(edits),backup)
PY
