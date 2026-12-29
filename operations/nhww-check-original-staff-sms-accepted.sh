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
row=db.execute("SELECT json FROM docs WHERE name='cases'").fetchone()
cases=json.loads(row[0])
if isinstance(cases,dict): cases=cases['cases']
case=next(item for item in cases if item['id']=='NC-20261229-001')
events=case.get('events',[])
assigned=[event for event in events if event.get('action')=='assign']
notices=db.execute("SELECT state FROM staff_sms_queue WHERE case_id=?", (case['id'],)).fetchall()
phone=db.execute("SELECT verified_phone,reply_notice FROM case_submit_contacts WHERE case_id=?", (case['id'],)).fetchone()
result={
    'assigned':bool(assigned),
    'awaiting_assignment':case.get('stage')=='待交办',
    'stage':case.get('stage'),
    'assigned_to_requested_staff':bool(assigned and (assigned[-1].get('to')=='钟小燕' or '钟小燕' in str(assigned[-1].get('assignee','')))),
    'sms_states':[row[0] for row in notices],
    'parent_phone_verified':bool(phone and str(phone[0]).endswith('9893')),
    'reply_sms_state':phone[1] if phone else None,
}
print(json.dumps(result,ensure_ascii=False))
if not result['assigned'] or not result['parent_phone_verified'] or 'accepted' not in result['sms_states']: raise SystemExit(3)
PY
