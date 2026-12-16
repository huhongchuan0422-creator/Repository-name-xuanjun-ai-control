#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import os, subprocess, tempfile
from pathlib import Path
from urllib.request import urlopen
from time import time
root = Path('/opt/nhww/current').resolve(strict=True)
path = root / 'public/authority-interactions.js'
old = path.read_bytes()
start = b'<label class="check" style="display:flex;align-items:center;min-height:44px;cursor:pointer"><input type="radio" name="flow-next-action" data-next-action value='
new = b'<label class="check" style="display:flex;align-items:center;gap:10px;min-height:44px;margin:0;padding:0;cursor:pointer"><input type="radio" name="flow-next-action" data-next-action style="flex:0 0 18px;width:18px;min-width:18px;height:18px;min-height:0;margin:0;padding:0;accent-color:var(--brand,#9e4a22)" value='
tail = b'<span>\x27+label+\x27</span></label>'
new_tail = b'<span style="white-space:nowrap">\x27+label+\x27</span></label>'
lines = old.splitlines(keepends=True)
matches = [i for i, line in enumerate(lines) if start in line and tail in line]
assert len(matches) == 1 or (not matches and any(new in line and new_tail in line for line in lines)), 'Unexpected workflow selector markup'
def write_atomic(data):
    mode = path.stat()
    fd, temp = tempfile.mkstemp(dir=path.parent, suffix='.js')
    try:
        with os.fdopen(fd,'wb') as handle:
            handle.write(data)
            os.fchown(handle.fileno(), mode.st_uid, mode.st_gid)
            os.fchmod(handle.fileno(), mode.st_mode & 0o777)
        subprocess.run(['node','--check',temp], check=True)
        os.replace(temp, path)
    finally:
        Path(temp).unlink(missing_ok=True)
changed = bool(matches)
if changed:
    i = matches[0]
    lines[i] = lines[i].replace(start, new).replace(tail, new_tail)
    with tempfile.NamedTemporaryFile(prefix='nhww-next-layout-', suffix='.js', dir='/var/tmp', delete=False) as backup:
        backup.write(old)
        print('Backup:', backup.name)
    write_atomic(b''.join(lines))
try:
    with urlopen(f'https://xuanjunai.xin/nhww/authority-interactions.js?layout_check={time():.0f}', timeout=20) as response:
        public = response.read()
        assert new in public and new_tail in public, 'Updated layout missing from public response'
except Exception:
    if changed:
        write_atomic(old)
    raise
print('NHWW_NEXT_LAYOUT_PUBLIC_OK')
PY
