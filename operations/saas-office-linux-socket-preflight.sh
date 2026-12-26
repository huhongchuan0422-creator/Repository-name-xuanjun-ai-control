#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import pwd, grp, stat, subprocess
scope=Path('/run/xuanjun-customer-api')
path=scope/'http.sock'
if not path.is_socket():raise SystemExit(131)
expected=pwd.getpwnam('xuanjun-customer')
group=grp.getgrnam('nginx')
if path.stat().st_gid!=group.gr_gid:raise SystemExit(132)
if not path.stat().st_mode&stat.S_IWGRP:raise SystemExit(133)
if scope.resolve()!=scope:raise SystemExit(134)
if (scope/'office.sock').exists() or (scope/'office.sock').is_symlink():raise SystemExit(135)
check=subprocess.run(['/usr/sbin/runuser','-u',expected.pw_name,'--','/usr/bin/test','-w',str(scope)])
if check.returncode:raise SystemExit(136)
groups=subprocess.check_output(['/usr/bin/id','-G',expected.pw_name],text=True).split()
deployed=subprocess.check_output(['/usr/bin/systemctl','show','xuanjun-customer-center.service','--property=SupplementaryGroups','--value'],text=True).split()
if str(group.gr_gid) not in groups and group.gr_name not in deployed:raise SystemExit(137)
PY
