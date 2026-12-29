#!/usr/bin/env bash
set -euo pipefail
exec 9>/run/lock/nhww-maintenance.lock
flock -n 9
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
/usr/bin/python3 - "$pid" <<'PY'
from pathlib import Path
import json, sqlite3, sys, time, urllib.request

endpoint = 'https://xuanjunai.xin/nhww/api/public/session'
def status():
    with urllib.request.urlopen(endpoint, timeout=8) as response:
        return json.load(response)

initial = status()
if initial.get('smsAvailable') is not True:
    raise SystemExit('SMS adapter is unavailable')
if initial.get('requireSubmissionPhone') is False:
    raise SystemExit(0)
paths = {entry.resolve() for entry in (Path('/proc') / sys.argv[1] / 'fd').iterdir()
         if entry.resolve().name == 'nc3.db'}
if len(paths) != 1:
    raise SystemExit('Could not identify the live application database')
db = sqlite3.connect(next(iter(paths)), timeout=8, isolation_level=None)
db.execute('BEGIN IMMEDIATE')
version, raw = db.execute("SELECT version,json FROM docs WHERE name='configuration'").fetchone()
config = json.loads(raw)
config['requireSubmissionPhone'] = False
db.execute("UPDATE docs SET version=?,json=?,updated_at=? WHERE name='configuration'",
           (version + 1, json.dumps(config, ensure_ascii=False), int(time.time() * 1000)))
db.execute('COMMIT')
try:
    current = status()
    if current.get('requireSubmissionPhone') is not False or current.get('smsAvailable') is not True:
        raise RuntimeError('Submission verification capability did not read back')
except Exception:
    with sqlite3.connect(next(iter(paths)), timeout=8) as rollback:
        rollback.execute("UPDATE docs SET version=?,json=?,updated_at=? WHERE name='configuration' AND version=?",
                         (version + 2, raw, int(time.time() * 1000), version + 1))
    raise
print('Production parent submission restored while the public form is updated')
PY
