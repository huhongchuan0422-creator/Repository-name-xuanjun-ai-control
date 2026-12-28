#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - 9f06b91e9911da8c4c6095960795f97133b7f15ba10cc873c693ece425fafb2f preflight <<'PY'
import hashlib,io,json,stat,sys,zipfile
from pathlib import Path
pin,mode=sys.argv[1:]
path=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
try:
    info=path.stat()
    if path.resolve()!=path or not stat.S_ISREG(info.st_mode) or info.st_mode&0o022 or info.st_size!=4169:
        sys.exit(211)
    raw=path.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=pin:sys.exit(212)
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        entries=archive.infolist()
        if (len(entries)!=3 or archive.comment or
                set(archive.namelist())!={'driver.py','operator.py','manifest.json'} or
                sum(entry.file_size for entry in entries)>16384):
            sys.exit(213)
        files={name:archive.read(name) for name in ('driver.py','operator.py')}
        manifest={name:{'sha256':hashlib.sha256(data).hexdigest(),'size':len(data)} for name,data in files.items()}
        if json.loads(archive.read('manifest.json'))!={'format':'xj-private-owner-recovery-v1','files':manifest}:
            sys.exit(214)
except Exception:
    sys.exit(210)
driver={'__name__':'registered_driver'}
exec(compile(files['driver.py'],'registered-driver','exec'),driver)
driver['run'](files['operator.py'],mode)
PY
