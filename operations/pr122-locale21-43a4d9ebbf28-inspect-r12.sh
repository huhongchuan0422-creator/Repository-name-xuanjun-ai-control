#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import shutil,os
assert min(shutil.disk_usage(d).free for d in ['/var/lib','/var/www','/var/log'])<128*1024*1024 or min(os.statvfs(d).f_favail for d in ['/var/lib','/var/www','/var/log'])<500
PY
