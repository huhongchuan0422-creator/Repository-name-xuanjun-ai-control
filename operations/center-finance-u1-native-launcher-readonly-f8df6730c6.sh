#!/bin/bash
set -euo pipefail
umask 077
# Only systemd's loaded unit metadata and a root-owned runtime's expected.json.
# No process environment, command output, paths, config or account data are emitted.
# Shanghai controller reports OWNER_SCRIPT_EXIT_N only:
# 64 + 1 drop-in loaded + 2 effective registered launcher + 4 original boot.py
#    + 8 verified expected HTTP digest available + 16 matches pre-upgrade HTTP
#    + 32 registered launcher and drop-in effective together, no reload pending.
# 10 not active, 11 changed during check, 12 systemd query unavailable.
/usr/bin/python3 -IB - <<'PY'
import json, os, re, stat, subprocess
from pathlib import Path

drop = '/etc/systemd/system/xuanjun-customer-center.service.d/96-center-registered-api.conf'
original = '598d7fe27d22f7c204fc5e96d16a55904c10869837e798da0fb93bbaa2074668'

def observed():
    data = subprocess.check_output([
        '/usr/bin/systemctl', '--no-pager', 'show', 'xuanjun-customer-center.service',
        '--property=ActiveState,SubState,NeedDaemonReload,ExecMainStartTimestampMonotonic,DropInPaths,ExecStart'
    ], timeout=8, env={'LC_ALL':'C'}, stderr=subprocess.DEVNULL).decode('utf8')
    fields = dict(row.split('=',1) for row in data.splitlines() if '=' in row)
    command = fields['ExecStart']
    # Limit the result to executable names. No other argument is retained.
    files = re.findall(r'(?:^|[=\s])(/[A-Za-z0-9_./@+-]+/(?:crm1533-existing-api|center_registered_supervisor|personal_supervisor|personal_management_entry|boot)\.py)(?=[\s;}]|$)', command)
    return (fields['ActiveState']=='active' and fields['SubState']=='running',
            drop in fields.get('DropInPaths','').split(), fields['NeedDaemonReload']=='no',
            fields['ExecMainStartTimestampMonotonic'], sorted(set(files)))

def expected(runtime):
    if not runtime.name.endswith('-runtime') or runtime.resolve(strict=True)!=runtime:
        return 0
    folder=runtime.stat()
    if folder.st_uid!=0 or folder.st_mode & 0o022:
        return 0
    fd=os.open(runtime/'expected.json', os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    with os.fdopen(fd, 'rb') as stream:
        st=os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid!=0 or st.st_mode & 0o022 or st.st_size>65536:
            return 0
        digest=json.loads(stream.read(65537))['scripts/pr122_customer_http.py']
        if type(digest) is not str or not re.fullmatch('[0-9a-f]{64}',digest):
            return 0
        return 8 | (16 if digest==original else 0)

def main():
    before=observed()
    running,loaded,synced,_,files=before
    if not running:
        return 10
    bits=64+int(loaded)
    if len(files)==1:
        launch=Path(files[0])
        if launch==Path('/usr/local/lib/xuanjun-customer-center/boot.py'):
            bits |= 4
        elif launch.name!='boot.py':
            bits |= 2
            if loaded and synced:
                bits |= 32
            try:
                bits |= expected(launch.parent)
            except (OSError, KeyError, TypeError, ValueError, RecursionError):
                pass
    return bits if observed()==before else 11

try:
    raise SystemExit(main())
except Exception:
    raise SystemExit(12) from None
PY
