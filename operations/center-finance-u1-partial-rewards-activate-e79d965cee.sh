#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - ed9b9af9f32bea05e06e44a8704b22458cb79f4b21426d7f90a9c1960f1883c0 activate <<'PY'
# SHELL_LOADER
from pathlib import Path
from hashlib import sha256
from io import BytesIO
from zipfile import ZipFile
import json,sys,stat
try:
    package,mode=sys.argv[1:]
    path=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+package+'.zip')
    st=path.lstat()
    if (path.resolve()!=path or not stat.S_ISREG(st.st_mode) or st.st_mode&2 or st.st_size>1024*1024):
        raise SystemExit(70)
    raw=path.read_bytes()
    if sha256(raw).hexdigest()!=package:
        raise SystemExit(71)
    with ZipFile(BytesIO(raw)) as z:
        files={'run.py','guard_candidate.py','compose_sh_intake_bundle.py','sh_intake_release_switch.py','manifest.json'}
        if len(z.namelist())!=len(files) or set(z.namelist())!=files or sum(i.file_size for i in z.infolist())>1024*1024:
            raise SystemExit(72)
        parts={name:z.read(name) for name in files}
    if json.loads(parts.pop('manifest.json'))!={k:sha256(v).hexdigest() for k,v in parts.items()}:
        raise SystemExit(73)
    exec(compile(parts['run.py'],'run.py','exec'))
    run(mode)
except Exception as error:
    try:
        diagnostic=report_failure(error) if 'report_failure' in globals() else 79
    except Exception:
        diagnostic=79
    raise SystemExit(diagnostic) from None
PY
