#!/usr/bin/env bash
set -euo pipefail
umask 077
exec 9>/run/lock/nhww-maintenance.lock
flock -n 9
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
/usr/bin/python3 - "$pid" <<'PY'
import json, os, re, sqlite3, sys
from pathlib import Path

paths={entry.resolve() for entry in (Path('/proc')/sys.argv[1]/'fd').iterdir()
       if entry.resolve().name=='nc3.db'}
if len(paths)!=1:raise SystemExit('Live database unavailable')
db=sqlite3.connect(next(iter(paths)).as_uri()+'?mode=ro', uri=True)
row=db.execute("SELECT json FROM docs WHERE name='nc1'").fetchone()
people=[person for person in json.loads(row[0])['people']
        if person.get('name')=='三中回响短信验收' and person.get('active') is not False]
if len(people)!=1:raise SystemExit('Dedicated acceptance person is ambiguous')
phone=str(people[0].get('phone','')).strip()
if not re.fullmatch(r'1[3-9][0-9]{5}9893',phone):
    raise SystemExit('Acceptance recipient does not match the approved suffix')
person=people[0]
account=person.get('accountId') or person.get('account_id')
rows=db.execute('SELECT a.id,a.active FROM accounts a JOIN acceptance_staff_accounts t ON t.account_id=a.id WHERE a.name=? AND a.person>=0',(person.get('identityKey') or person['name'],)).fetchall()
if len(rows)!=1 or rows[0][1]!=1 or (account is not None and str(rows[0][0])!=str(account)):
    raise SystemExit('Dedicated test staff login is not enabled')
print('Dedicated acceptance staff login linked and enabled')
PY
