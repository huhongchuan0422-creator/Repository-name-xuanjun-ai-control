#!/bin/bash
set -eu
exec /usr/bin/python3 -IB - <<'PY'
import os, shutil
# Capacity in half-GiB increments only; no machine-specific or customer data.
# Check whether a conservative 1 GiB staging allowance leaves at least 5 GiB free.
half=min(100,shutil.disk_usage('/').free//(512*1024**2))
raise SystemExit(0 if half>=12 else 100+int(half))
PY
