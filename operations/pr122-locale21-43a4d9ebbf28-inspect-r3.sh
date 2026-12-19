#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import json,hashlib
d=json.loads(Path('/tmp/pr122-locale21-43a4d9ebbf28-inspect.jsonl').read_bytes())
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
p=Path('/var/lib/xj-cloud-release-intake/orbit21-e0ea8925-routes')
assert hashlib.sha256(conf.read_bytes()).hexdigest()==d['conf']==(p/'ok').read_text()
assert conf.read_bytes()==(p/'vhost.after').read_bytes()
assert d['state']=='ROLLED_BACK' and d['current']=='pr122-orbit21-e0ea8925-r2'
assert any(code==404 for code in d['status'].values())
PY
