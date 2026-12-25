#!/usr/bin/env bash
set -euo pipefail
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
python3 - "$pid" <<'PY'
from pathlib import Path
import sys

entries = Path(f'/proc/{int(sys.argv[1])}/environ').read_bytes().split(b'\0')
keys = {name for name, _, value in (entry.partition(b'=') for entry in entries) if value}
access_key = {b'ALIBABA_CLOUD_ACCESS_KEY_ID', b'ALIBABA_CLOUD_ACCESS_KEY_SECRET'} <= keys
role = b'ALIBABA_CLOUD_ECS_METADATA' in keys
oidc = {b'ALIBABA_CLOUD_ROLE_ARN', b'ALIBABA_CLOUD_OIDC_PROVIDER_ARN', b'ALIBABA_CLOUD_OIDC_TOKEN_FILE'} <= keys
credential_file = b'ALIBABA_CLOUD_CREDENTIALS_FILE' in keys
if not (access_key or role or oidc or credential_file):
    raise SystemExit(72)
PY
