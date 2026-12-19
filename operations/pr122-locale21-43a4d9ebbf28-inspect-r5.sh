#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import os,shutil
b=Path('/var/www/wenwenwenyiyiyi.work')
assert (b/'current').resolve().name=='pr122-orbit21-e0ea8925-r2'
p=b/'current/public'
needed=sum(f.stat().st_size for f in p.rglob('*') if f.is_file())
assert shutil.disk_usage(b).free>needed+268435456
assert os.statvfs(b).f_favail>len(list(p.rglob('*')))+1000
PY
