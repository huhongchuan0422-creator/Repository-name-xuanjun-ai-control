#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import os,shutil,json
b=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-locale21-43a4d9ebbf28'
assert (b/'current').resolve().name=='pr122-orbit21-e0ea8925-r2'
assert json.loads((b/'transactions'/(name+'.json')).read_bytes())['state']=='ROLLED_BACK'
p=b/'releases'/name/'public'
assert p.resolve()==p and p.is_dir()
total=sum(f.stat().st_size for f in p.rglob('*') if f.is_file())
assert shutil.disk_usage(b).free<total+268435456
assert (Path('/var/lib/xj-cloud-release-intake')/name/'source.tar.gz').stat().st_size>100000
PY
