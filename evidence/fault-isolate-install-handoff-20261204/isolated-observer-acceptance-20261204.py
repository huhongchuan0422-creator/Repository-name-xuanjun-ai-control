"""Maintenance-only synthetic acceptance; never a production ledger or claim.
Uses installed isolate modules and actual HTTP class method, no bound listener.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import sys
import time

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--scripts', required=True, help='original approved isolated target scripts')
p.add_argument('--workdir', required=True, help='NEW private operation directory; never an existing DB')
p.add_argument('--operation-ref', required=True, help='actual maintenance operation receipt ref')
a = p.parse_args()
root = pathlib.Path(a.workdir).resolve()
root.mkdir(mode=0o700, parents=False, exist_ok=False)
sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(a.scripts).resolve()))
report = {'operation_ref': a.operation_ref,
          'nature': 'MAINTENANCE_ISOLATE_SYNTHETIC_NOT_REAL_SOURCE',
          'started_at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
          'fixture_workdir': str(root), 'production_claims': 0,
          'resident_service_test': False, 'whole_chain': 'NOT_RUN',
          'code_rollback': 'MAINTENANCE_SEPARATE_STEP_NOT_RUN'}
s = None
try:
    import task_supervisor as ts
    import fault_intake as fi
    import task_supervisor_runtime as runtime
    from task_center_app import TaskCenterHTTPServer
    report['loaded_modules'] = {m.__name__: {
        'path': m.__file__,
        'sha256': hashlib.sha256(pathlib.Path(m.__file__).read_bytes()).hexdigest()}
        for m in (ts, fi, runtime)}
    now = time.time()
    s = ts.Supervisor(str(root / 'synthetic.sqlite'), clock=lambda: now)
    task = 'isolated-observer-origin'
    s.register(dict(task_id=task, parent_task_id='isolated-parent',
        stage='develop', owner='synthetic-role', entry='WORK',
        checkpoint_sha256='a'*64, spec_sha256='b'*64,
        next_action='KEEP_OR_RECONCILE_SAME_TASK', dependencies=[],
        completion_conditions=[], **{n: now+2000 for n in fi.DEADLINE_FIELDS}), now=now)
    args = dict(task_id=task, attempt_id='synthetic-unclaimed-attempt',
                kind='EXECUTION_UNKNOWN', owner='synthetic-role', entry='WORK',
                evidence={'source': 'approved-isolate-fixture', 'case': 'marker-recovery'})
    fid = fi.fault_task_id(task, args['attempt_id'], args['kind'], args['evidence'])
    fi.mark_intake_pending(s, now=now, **args)
    def snapshot():
        return {'tickets': fi.list_fault_tickets(s, task),
                'refs_count': s.db.execute("SELECT count(*) FROM events WHERE task_id=? AND kind='FAULT_INTAKE_REFS'", (fid,)).fetchone()[0],
                'markers': [dict(row) for row in s.db.execute("SELECT event_id,delivered_at FROM outbox WHERE event_id LIKE 'fault-intake-pending:%'")],
                'origin': {k:s._task(task)[k] for k in ('state','owner','attempt_id','lease_id','fence','epoch')}}
    report['before'] = snapshot()
    clock = [1000.0]
    observer = runtime.CorrectionObserver(str(root / 'synthetic.sqlite'), interval=300, clock=lambda:clock[0])
    # Original class and actual method, without starting listener/service or
    # using a replacement observer implementation. Cadence clock is synthetic.
    server = TaskCenterHTTPServer.__new__(TaskCenterHTTPServer)
    server.correction_observer = observer
    server.service_actions()
    report['first_status'] = dict(observer.status)
    report['after_first'] = snapshot()
    clock[0] += 300
    server.service_actions()
    report['second_status'] = dict(observer.status)
    report['after_second'] = snapshot()
    assert report['before']['tickets'] == []
    assert report['first_status']['intake_recovery']['reconciled'] == 1
    assert report['second_status']['intake_recovery']['reconciled'] == 0
    assert report['second_status']['intake_recovery']['receipt_reconciled'] == 0
    assert len(report['after_first']['tickets']) == 1
    assert report['after_first']['tickets'][0]['stage'] == fi.STAGE
    assert report['after_first']['tickets'][0]['next_action'] == 'RECONCILE_EFFECT_ONLY'
    assert report['after_first']['refs_count'] == 1
    assert all(m['delivered_at'] is not None for m in report['after_first']['markers'])
    assert report['after_second'] == report['after_first']
    assert report['after_second']['origin'] == report['before']['origin']
    report.update(fault_id=fid, phase=fi.STAGE,
                  trigger='TaskCenterHTTPServer.service_actions->CorrectionObserver.tick->fault_intake_recovery',
                  fixture_result='PASSED', exit_code=0,
                  whole_chain='NOT_ACCEPTED_SITE_LOAD_AND_ROLLBACK_SEPARATE',
                  claim_authentication_proven=False,
                  explanation='Synthetic UNKNOWN marker recovery only; not a real failure/claim, no repair execution callbacks or resident service proof.')
except Exception as exc:
    report.update(exit_code=1, fixture_result='FAILED', first_error_type=type(exc).__name__,
                  whole_chain='NOT_ACCEPTED')
finally:
    if s is not None:
        s.close()
report['finished_at'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
(root / 'receipt.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+chr(10))
print(json.dumps(report, ensure_ascii=False, indent=2))
sys.exit(report['exit_code'])
