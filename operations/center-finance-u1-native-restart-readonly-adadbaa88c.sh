#!/bin/bash
set -euo pipefail
umask 077
# Run 53254410489, UTC 2027-01-02 05:30:11..05:30:41, including auto-rollback.
# This controller reports only OWNER_SCRIPT_EXIT_N. No application messages,
# process command lines, request data, environment, paths or credentials.
# 10 inactive now; 11 state changed; 12 insufficient manager events;
# 13 no bounded pair; 14 manager data unavailable; 15 rollback start unstable.
# 20..29 candidate failed before systemd Started, 30..39 failed after Started.
# Units: 0 unspecified, 1 exit code, 2 signal/core, 3 timeout, 4 resources/OOM,
# 5 start limit, 6 watchdog, 7 exec/setup, 8 automatic restart, 9 clean early exit.
# 40 uninterrupted running interval up to rollback, so the composite health
# probe did not pass; this cannot distinguish HTTP checks without probe data.
# 41 two starts but no positive stop marker; 42 timeline inconsistent.
/usr/bin/python3 -IB - <<'PY'
import json, subprocess

unit = 'xuanjun-customer-center.service'
events = {
    '7d4958e842da4a758f6c1cdc7b36dcc5': 'starting',
    '39f53479d3a045ac8e11786248231fbf': 'started',
    'be02cf6855d2428ba40df7e9d022f03d': 'failed',
    'de5b426a63be47a7b6ac3eaac82e2f6f': 'stopping',
    '9d1aaa27d60140bd96365438aad20286': 'stopped',
    '5eb03494b6584870a536b337290809b3': 'restart',
    '7ad2d189f7e94e70a38c781354912448': 'success',
    '98e322203f7a4ed290d09fe03c09fe15': 'exit',
}

def query(*cmd):
    return subprocess.check_output(cmd, stderr=subprocess.DEVNULL, timeout=8,
                                   env={'LC_ALL': 'C', 'TZ': 'UTC'})

def state():
    raw = query('/usr/bin/systemctl', '--no-pager', 'show', unit,
                '--property=ActiveState,SubState,Result,ExecMainStartTimestampMonotonic,NRestarts')
    return dict(row.split('=', 1) for row in raw.decode('ascii').splitlines())

def category(record):
    result = record.get('UNIT_RESULT') or record.get('RESULT') or record.get('JOB_RESULT')
    if result in ('timeout', 'timeout-clean'):
        return 3
    if result in ('resources', 'oom-kill'):
        return 4
    if result == 'start-limit-hit':
        return 5
    if result == 'watchdog':
        return 6
    if result in ('signal', 'core-dump') or record.get('EXIT_CODE') in ('killed', 'dumped'):
        return 2
    status = record.get('EXIT_STATUS', '')
    if str(status).isdigit() and 200 <= int(status) <= 245:
        return 7
    if result == 'exit-code' or (record.get('EXIT_CODE') == 'exited' and status not in ('', '0')):
        return 1
    return 0

def main():
    before = state()
    if before.get('ActiveState') != 'active' or before.get('SubState') != 'running':
        return 10
    # Only PID 1 lifecycle records for this unit, in the activation window.
    # journalctl filters the fields before emitting the JSON stream.
    raw = query('/usr/bin/journalctl', '--system', '-b', '--quiet', '--no-pager',
                '--since=2027-01-02 05:30:08', '--until=2027-01-02 05:30:44',
                '--output=json',
                '--output-fields=MESSAGE_ID,UNIT_RESULT,JOB_RESULT,RESULT,EXIT_CODE,EXIT_STATUS',
                '_PID=1', 'UNIT='+unit, *('MESSAGE_ID='+event for event in events))
    if state() != before:
        return 11
    rows = [json.loads(line) for line in raw.splitlines() if line]
    if not rows:
        return 12
    kinds = [events[row['MESSAGE_ID']] for row in rows]
    starts = [n for n, value in enumerate(kinds) if value == 'starting']
    if len(starts) < 2 or 'started' not in kinds[starts[-1]:]:
        return 13
    first, last = starts[0], starts[-1]
    if any(kind in ('exit', 'failed', 'restart', 'stopping', 'stopped') for kind in kinds[last:]):
        return 15
    # The current main process must be the one launched at rollback, not a
    # later unrelated deployment, even if the unit is active again now.
    main_us = int(before['ExecMainStartTimestampMonotonic'])
    if abs(main_us - int(rows[last]['__MONOTONIC_TIMESTAMP'])) > 5000000:
        return 42
    segment = kinds[first:last]
    stop = segment.index('stopping') if 'stopping' in segment else len(segment)
    sequence = segment[:stop]
    base = 30 if 'started' in sequence else 20
    failures = [category(rows[first+i]) for i, kind in enumerate(sequence)
                if kind in ('exit', 'failed')]
    if failures:
        return base + next((n for n in (7, 4, 6, 3, 5, 2, 1) if n in failures), 0)
    if 'restart' in segment or len(starts) > 2:
        return base + 8
    if 'success' in sequence or 'stopped' in sequence:
        return base + 9
    if 'started' not in sequence:
        return 13
    if stop == len(segment):
        return 41
    elapsed = int(rows[first+stop]['__MONOTONIC_TIMESTAMP']) - int(rows[first]['__MONOTONIC_TIMESTAMP'])
    return 40 if elapsed >= 11000000 else 42

try:
    raise SystemExit(main())
except Exception:
    raise SystemExit(14) from None
PY
