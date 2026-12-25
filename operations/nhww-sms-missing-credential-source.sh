#!/usr/bin/env bash
set -euo pipefail
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
python3 - "$pid" <<'PY'
from pathlib import Path
import pwd
import sys

proc = Path('/proc') / str(int(sys.argv[1]))
entries = (proc / 'environ').read_bytes().split(b'\0')
environment = {key: value for key, sep, value in (item.partition(b'=') for item in entries) if sep and value}
names = (b'ALIBABA_CLOUD_ACCESS_KEY_ID', b'ALIBABA_CLOUD_ACCESS_KEY_SECRET',
         b'ALIBABA_CLOUD_ECS_METADATA', b'ALIBABA_CLOUD_ROLE_ARN',
         b'ALIBABA_CLOUD_CREDENTIALS_FILE', b'NC_PUBLIC_SMS_ADAPTER')
if any(name in environment for name in names):
    raise SystemExit(1)
home = Path(pwd.getpwuid(proc.stat().st_uid).pw_dir)
if (home / '.alibabacloud' / 'credentials').is_file():
    raise SystemExit(1)
PY
