#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import hashlib, os, re, subprocess, tempfile
from pathlib import Path
from urllib.request import urlopen
root = Path('/opt/nhww/current/public').resolve(strict=True)
script = root / 'live-scheme1.js'
before = script.read_bytes()
source = before.decode('utf-8')
anchor=" actions.append(button);card.append(actions);"
assert source.count(anchor)==1
source=source.replace(anchor,""" card.classList.add('case-banner-with-archive');
 card.style.setProperty('flex-wrap','wrap');
 actions.style.cssText='width:100%;flex:0 0 100%;justify-content:flex-end;margin-top:4px';
 button.style.cssText='flex:0 0 auto;min-width:max-content;white-space:nowrap';
 actions.append(button);card.append(actions);""",1)
after = source.encode()
assert b'case-banner-with-archive' in after
tag = hashlib.sha256(after).hexdigest()[:16].encode()
pattern = rb'(src="live-scheme1\.js)(?:\?[^"]*)?"'
edits = {script: (before,after)}
for path in sorted(root.glob('*.html')):
    if path.is_symlink():
        continue
    original = path.read_bytes()
    updated = re.sub(pattern, lambda match: match[1]+b'?v=NHWW-'+tag+b'"', original)
    if updated != original:
        edits[path]=(original,updated)
assert root/'admin.html' in edits, 'No administrator entry update'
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
    with urlopen(base+'admin.html?layout='+tag.decode(),timeout=15) as r:
        assert b'live-scheme1.js?v=NHWW-'+tag in r.read()
    with urlopen(base+'live-scheme1.js?v=NHWW-'+tag.decode(),timeout=15) as r:
        assert r.read()==after
except Exception:
    for path in reversed(applied):
        write(path,edits[path][0])
    raise
print('NHWW_ARCHIVE_LAYOUT_OK',tag.decode(),len(edits),backup)
PY
