#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import json
p=Path('/tmp/pr122-locale21-43a4d9ebbf28-inspect.jsonl')
assert p.is_file() and not p.is_symlink() and p.stat().st_uid==0
r=json.loads(p.read_bytes())
b=Path('/var/www/wenwenwenyiyiyi.work')
assert (b/'current').resolve().name==r['current']=='pr122-orbit21-e0ea8925-r2'
assert r['state']=='ROLLED_BACK'
assert json.loads((b/'transactions/pr122-locale21-43a4d9ebbf28.json').read_bytes())['state']=='ROLLED_BACK'
PY
