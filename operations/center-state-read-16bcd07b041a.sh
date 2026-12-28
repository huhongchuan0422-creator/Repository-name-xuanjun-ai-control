#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - 16bcd07b041afb9f81082c1468d77e48fb15c9f241035b8a4069c067cfd5f691 <<'PY'
import hashlib,io,stat,sys,zipfile
from pathlib import Path
pin=sys.argv[1]
path=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
try:
    info=path.stat()
    if path.resolve()!=path or not stat.S_ISREG(info.st_mode) or info.st_mode&0o022 or info.st_size!=2605:
        sys.exit(211)
    raw=path.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=pin:sys.exit(212)
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        entries=archive.infolist()
        if len(entries)!=1 or archive.comment or entries[0].filename!='read.py' or entries[0].file_size>16384:
            sys.exit(213)
        source=archive.read('read.py')
except Exception:
    sys.exit(210)
exec(compile(source,'registered-read','exec'),{'__name__':'__main__'})
PY
