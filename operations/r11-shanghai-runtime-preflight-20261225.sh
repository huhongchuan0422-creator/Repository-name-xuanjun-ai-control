#!/bin/bash
set -eu
exec /usr/bin/python3 -IB - <<'PY'
import importlib.util, shutil, sys
# Read-only presence and storage checks. No services, installs, or data reads.
browser=any(shutil.which(x) for x in ('chromium','chromium-browser','google-chrome','google-chrome-stable','firefox'))
playwright=importlib.util.find_spec('playwright') is not None
node=shutil.which('node') is not None
ocr=shutil.which('tesseract') is not None
free=shutil.disk_usage('/').free >= 2*1024**3
python=sys.version_info >= (3,10)
mask=(not browser)*1+(not playwright)*2+(not node)*4+(not ocr)*8+(not free)*16+(not python)*32
raise SystemExit(0 if mask==0 else 64+mask)
PY
