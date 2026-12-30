#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from importlib.metadata import version, PackageNotFoundError
requirements=(('python-docx','1.2.0'),('cn2an','0.5.24'),('lxml','6.0.2'),('typing-extensions','4.15.0'),('pypdfium2','5.16.1'),('defusedxml','0.7.1'))
missing=0
for i,(name,pin) in enumerate(requirements):
    try:
        if version(name)==pin:continue
    except PackageNotFoundError:pass
    missing|=1<<i
raise SystemExit(60+missing if missing else 0)
PY
