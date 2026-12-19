#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import json,shutil
from pathlib import Path
b=Path('/var/www/wenwenwenyiyiyi.work')
n='pr122-locale21-43a4d9ebbf28'
p=Path('/var/lib/xj-cloud-release-intake')/n
rows=json.loads((p/'bundle/candidate-manifest.json').read_bytes())['files']
assert (b/'current').resolve().name=='pr122-orbit21-e0ea8925-r2'
assert not p.with_name(n+'-r3').exists()
assert shutil.disk_usage(b).free<sum(r['size'] for r in rows)+268435456
PY
