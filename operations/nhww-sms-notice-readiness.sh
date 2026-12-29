#!/usr/bin/env bash
set -euo pipefail
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
/usr/bin/python3 - "$pid" <<'PY'
import sys
from pathlib import Path

root = Path('/opt/nhww/current/backend')
source = (root / 'server.mjs').read_text()
env = (Path('/proc') / sys.argv[1] / 'environ').read_bytes().split(b'\0')
checks = {
    'dedicated_account': 'acceptance_staff_accounts' in source,
    'teacher_event_hook': 'caseNotices.commit' in source,
    'teacher_dispatcher': 'caseNotices.pump' in source,
    'teacher_switch': b'NC_STAFF_SMS_ENABLED=1' in env,
    'parent_reply_hook': 'publicAuth.notifyReply' in source,
}
if not all(checks.values()):
    raise SystemExit('SMS notification readiness incomplete')
print('All production SMS notification hooks and switches are present')
PY
