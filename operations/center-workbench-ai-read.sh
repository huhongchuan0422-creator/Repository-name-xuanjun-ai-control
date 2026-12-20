#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import stat
endpoint=Path('/run/xuanjun-customer-ai/reply.sock')
if not endpoint.exists():raise SystemExit(31)
if endpoint.resolve()!=endpoint or not stat.S_ISSOCK(endpoint.lstat().st_mode):raise SystemExit(32)
print('CENTER_AI_SOCKET_PRESENT')
PY
