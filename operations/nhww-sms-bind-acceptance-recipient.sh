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
path=Path('/etc/nhww-sms/acceptance.env')
value='NC_SMS_ACCEPTANCE_RECIPIENT='+phone+'\n'
if path.exists():
    if path.is_symlink() or path.read_text()!=value:raise SystemExit('Conflicting recipient configuration')
else:
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    with os.fdopen(fd,'w') as stream:stream.write(value)
print('Dedicated SMS recipient configured: suffix 9893')
PY
dir=/etc/systemd/system/nhww.service.d
test -f "$dir/82-sms-adapter.conf"
dropin="$dir/83-sms-acceptance.conf"
if test -e "$dropin"; then
  exit 0
fi
printf '[Service]\nEnvironmentFile=/etc/nhww-sms/acceptance.env\n' >"$dropin"
rollback() {
  rm -f -- "$dropin"
  systemctl daemon-reload
  systemctl restart nhww.service
}
trap rollback ERR
systemctl daemon-reload
systemctl restart nhww.service
curl --fail --silent --show-error --retry 2 --max-time 6 https://xuanjunai.xin/nhww/api/public/session |
  python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["smsAvailable"] and d["requireSubmissionPhone"]'
trap - ERR
