#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import os
engine=Path('/usr/bin/tesseract')
roots=[p for p in Path('/usr/share/tesseract-ocr').glob('*/tessdata') if p.is_dir()]
mask=0 if engine.is_file() and os.access(engine,os.X_OK) else 1
if not any((root/'chi_sim.traineddata').is_file() for root in roots):mask|=2
if not any((root/'eng.traineddata').is_file() for root in roots):mask|=4
if not any(all((r/(lang+'.traineddata')).is_file() for lang in ('chi_sim','eng')) for r in roots):mask|=8
raise SystemExit(40+mask if mask else 0)
PY
