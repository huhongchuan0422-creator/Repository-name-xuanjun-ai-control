#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import platform,sys
if sys.platform!='linux' or platform.python_implementation()!='CPython':raise SystemExit(49)
if sys.version_info.major!=3 or not 9<=sys.version_info.minor<=14:raise SystemExit(50)
arch={'x86_64':60,'aarch64':80}.get(platform.machine())
if not arch:raise SystemExit(51)
kind,version=platform.libc_ver()
if kind!='glibc' or tuple(map(int,version.split('.')[:2]))<(2,28):raise SystemExit(52)
raise SystemExit(arch+sys.version_info.minor)
PY
