"""One mechanical supervision tick on an admitted canonical ledger.

Never creates or migrates a ledger, loads submitted code, starts a worker, or
grants authority.  The independently admitted provider consumes the outbox.
"""
from __future__ import print_function

import argparse
import fcntl
import hashlib
import json
import os
import sqlite3
import stat
import tempfile
import time

import task_supervisor as supervisor_module
from task_supervisor import (Supervisor, SUPERVISOR_APPLICATION_ID,
                             SUPERVISOR_SCHEMA_VERSION, canonical)


def private_parent(path):
    parent = os.path.dirname(path)
    if not os.path.isabs(path) or os.path.realpath(parent) != parent:
        raise ValueError('HOLD_CANONICAL_PATH_REQUIRED')
    info = os.lstat(parent)
    if (not stat.S_ISDIR(info.st_mode) or info.st_uid != os.geteuid()
            or stat.S_IMODE(info.st_mode) != 0o700):
        raise ValueError('HOLD_PRIVATE_LEDGER_DIRECTORY_REQUIRED')


def _identity(info):
    return '%d:%d' % (info.st_dev, info.st_ino)


def _validate_open_file(path, fd, identity):
    info = os.fstat(fd)
    if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid()
            or stat.S_IMODE(info.st_mode) != 0o600 or info.st_nlink != 1):
        raise ValueError('HOLD_PRIVATE_REGULAR_LEDGER_REQUIRED')
    if identity != _identity(info):
        raise ValueError('HOLD_LEDGER_IDENTITY_CHANGED')
    current = os.lstat(path)
    if (not stat.S_ISREG(current.st_mode)
            or (current.st_dev, current.st_ino) != (info.st_dev, info.st_ino)):
        raise ValueError('HOLD_LEDGER_IDENTITY_CHANGED')
    return info


def open_admitted_ledger(path, identity):
    """Open once with NOFOLLOW and pin the exact inode for SQLite."""
    private_parent(path)
    fd = os.open(path, os.O_RDWR | os.O_NOFOLLOW)
    db = None
    try:
        info = _validate_open_file(path, fd, identity)
        uri = 'file:/proc/self/fd/%d?mode=rw' % fd
        db = sqlite3.connect(uri, uri=True, timeout=5,
                             isolation_level='IMMEDIATE')
        db.row_factory = sqlite3.Row
        db.execute('PRAGMA foreign_keys=ON')
        if (db.execute('PRAGMA application_id').fetchone()[0]
                != SUPERVISOR_APPLICATION_ID or
                db.execute('PRAGMA user_version').fetchone()[0]
                != SUPERVISOR_SCHEMA_VERSION):
            raise ValueError('HOLD_CANONICAL_SCHEMA_MAPPING_REQUIRED')
        probe = Supervisor.__new__(Supervisor)
        probe.db = db
        probe._validate_schema(allow_previous=False)
        if db.execute('PRAGMA quick_check').fetchone()[0] != 'ok':
            raise ValueError('HOLD_LEDGER_INTEGRITY')
        if db.execute('PRAGMA journal_mode').fetchone()[0].lower() != 'wal':
            raise ValueError('HOLD_CANONICAL_WAL_REQUIRED')
        _validate_open_file(path, fd, identity)
        return fd, db, info
    except Exception:
        if db is not None:
            db.close()
        os.close(fd)
        raise


def admitted_ledger(path, identity):
    fd, db, info = open_admitted_ledger(path, identity)
    db.close()
    os.close(fd)
    return info


def acquire_lock(path):
    private_parent(path)
    fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    try:
        info = os.fstat(fd)
        current = os.lstat(path)
        if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid()
                or stat.S_IMODE(info.st_mode) != 0o600 or info.st_nlink != 1
                or (current.st_dev, current.st_ino)
                   != (info.st_dev, info.st_ino)):
            raise ValueError('HOLD_UNSAFE_SUPERVISOR_LOCK')
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return fd
    except Exception:
        os.close(fd)
        raise


def publish(path, value):
    private_parent(path)
    if os.path.lexists(path):
        info = os.lstat(path)
        if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid()
                or stat.S_IMODE(info.st_mode) != 0o600 or info.st_nlink != 1):
            raise ValueError('HOLD_UNSAFE_SNAPSHOT')
    encoded = canonical(value).encode('utf-8')
    if len(encoded) > 1024 * 1024:
        raise ValueError('HOLD_SNAPSHOT_LIMIT')
    fd, temporary = tempfile.mkstemp(prefix='.supervisor-',
                                     dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, 'wb') as stream:
            stream.write(encoded)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        directory_fd = os.open(os.path.dirname(path),
                               os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            os.fsync(directory_fd)
        finally:
            os.close(directory_fd)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def tick(path, identity, snapshot, now=None, correction_interval=300):
    if type(correction_interval) is not int or correction_interval not in (180,300):
        raise ValueError('CORRECTION_INTERVAL_180_OR_300_REQUIRED')
    if snapshot != path + '.supervisor.json':
        raise ValueError('HOLD_FIXED_SNAPSHOT_REQUIRED')
    lock = acquire_lock(path + '.supervisor.lock')
    ledger_fd = None
    supervisor = None
    try:
        ledger_fd, db, info = open_admitted_ledger(path, identity)
        # No path reopen: all mutations use the connection pinned to ledger_fd.
        supervisor = Supervisor.__new__(Supervisor)
        supervisor.path = path
        supervisor.clock = time.time
        supervisor.db = db
        _validate_open_file(path, ledger_fd, identity)
        now = time.time() if now is None else now
        actions = supervisor.scan(now=now)
        corrections = supervisor.correction_rules(now=now, interval=correction_interval)
        source_hashes = {}
        sources = {
            'task_supervisor.py': supervisor_module.__file__,
            'task_supervisor_runtime.py': __file__,
            'task_supervisor_runtime_entry.py': os.path.join(
                os.path.dirname(__file__), 'task_supervisor_runtime_entry.py'),
        }
        for name, source_path in sources.items():
            with open(source_path, 'rb') as source:
                source_hashes[name] = hashlib.sha256(source.read()).hexdigest()
        supervisor.supervisor_heartbeat(
            'mechanical-tick', 'pid:%d' % os.getpid(),
            source_hashes['task_supervisor_runtime.py'], now=now)
        # Review round-2 (20261130): the mechanical tick is the original
        # supervision entry, so it consumes durable FAULT_INTAKE_PENDING
        # markers itself — a crash no longer waits for a manual helper
        # call. The recovery path is register-only by construction
        # (fault_intake.reconcile_intake_pending never executes, re-drives,
        # replays or mutates the origin task, and opens no claim); it is
        # contained here so an intake failure can never change this tick's
        # supervision result, and the module digest is bound into the
        # report so the recovery provenance names the exact code that ran.
        intake_recovery = {'state': 'INTAKE_MODULE_UNAVAILABLE',
                           'reconciled': 0, 'receipt_reconciled': 0,
                           'source_sha256': None}
        try:
            import fault_intake
            recovered = fault_intake.reconcile_intake_pending(supervisor,
                                                              now=now)
            # Review round-3 (slice E): the same mechanical pass also closes
            # the durable-FAILED-receipt -> first-intake gap from the read-
            # only receipt facts (register-only, zero execute/claim).
            receipts = fault_intake.reconcile_native_receipts(supervisor,
                                                              now=now)
            intake_recovery = {'state': 'REGISTER_ONLY_NO_EXECUTION',
                               'reconciled': len(recovered),
                               'receipt_reconciled': len(receipts),
                               'source_sha256':
                               fault_intake.fault_intake_source_sha256()}
        except Exception as failure:
            intake_recovery['error'] = type(failure).__name__
        # One explicit read transaction gives tasks and outbox one DB snapshot.
        supervisor.db.execute('BEGIN')
        try:
            rows = supervisor.db.execute('''SELECT task_id,parent_task_id,stage,
              state,owner,entry,run_id,session_id,attempt_id,checkpoint_sha256,
              spec_sha256,lease_id,fence,epoch,next_action,last_real_progress_at,
              progress_deadline,receipt_deadline,started_deadline,terminal_deadline,
              handoff_deadline,recovery_level FROM tasks ORDER BY task_id''')
            tasks = [dict(row) for row in rows]
            outbox = supervisor.db.execute('''SELECT outbox_id,task_id,attempt_id,
              event_id,attempts,next_attempt_at,delivered_at,dead_lettered_at
              FROM outbox WHERE delivered_at IS NULL ORDER BY outbox_id''')
            pending = [dict(row) for row in outbox]
            supervisor.db.commit()
        except Exception:
            supervisor.db.rollback()
            raise
        _validate_open_file(path, ledger_fd, identity)
        report = {'schema': 1, 'state': 'SCAN_COMPLETED_PROVIDER_NOT_ADMITTED',
                  'observed_at': now, 'runtime_sha256':
                  source_hashes['task_supervisor_runtime.py'],
                  'source_sha256': source_hashes,
                  'ledger_identity': _identity(info), 'tasks': tasks,
                  'actions': actions, 'pending_outbox': pending,
                  'correction_rules': corrections,
                  'fault_intake_recovery': intake_recovery,
                  'provider': 'CAPABILITY_UNAVAILABLE',
                  'dispatch_performed': False, 'authority_effect': 'NONE',
                  'liveness': 'TICK_OBSERVED_NOT_CONTINUOUS_SERVICE_PROOF'}
        publish(snapshot, report)
        return report
    finally:
        if supervisor is not None:
            supervisor.close()
        if ledger_fd is not None:
            os.close(ledger_fd)
        os.close(lock)


class CorrectionObserver:
    """Existing HTTP server loop hook; no extra thread/service and no DB writes."""
    def __init__(self,path,interval=300,clock=None):
        if type(interval) is not int or interval not in (180,300):raise ValueError('CORRECTION_INTERVAL_180_OR_300_REQUIRED')
        self.path=os.path.realpath(path);self.interval=interval;self.clock=clock or time.monotonic
        self.next_check=0;self.last_report=None
        self.status={'state':'WAITING_FIRST_OBSERVATION','interval':interval,'dispatch_performed':False,'business_mutation':False}
    def tick(self):
        now=self.clock()
        if now<self.next_check:return
        self.next_check=now+self.interval
        db=None
        try:
            from urllib.parse import quote
            if not os.path.isfile(self.path):raise ValueError('EXISTING_DB_REQUIRED')
            db=sqlite3.connect('file:'+quote(self.path)+'?mode=ro',uri=True,timeout=.25)
            db.row_factory=sqlite3.Row;db.execute('PRAGMA query_only=ON');db.execute('PRAGMA temp_store=MEMORY')
            deadline=time.monotonic()+0.1
            db.set_progress_handler(lambda:1 if time.monotonic()>deadline else 0,500)
            s=Supervisor.__new__(Supervisor);s.db=db;s.path=self.path;s.clock=time.time
            report=s.correction_rules(now=time.time(),interval=self.interval,observe_only=True)
            self.last_report=report
            self.status={'state':'OBSERVATION_ONLY','interval':self.interval,'observed_at':time.time(),
                'task_count':len(report['observations']),'finding_count':sum(len(x['findings']) for x in report['observations']),
                'dispatch_performed':False,'business_mutation':False}
        except Exception:
            self.last_report=None
            self.status={'state':'HOLD_OBSERVATION_SOURCE_UNAVAILABLE','interval':self.interval,'dispatch_performed':False,'business_mutation':False}
        finally:
            if db is not None:db.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--ledger', required=True)
    parser.add_argument('--ledger-identity', required=True)
    parser.add_argument('--release-manifest', required=True)
    parser.add_argument('--release-manifest-sha256', required=True)
    parser.add_argument('--verify-only', action='store_true')
    parser.add_argument('--correction-interval', type=int, choices=(180,300), default=300)
    args = parser.parse_args()
    if os.geteuid() == 0:
        raise SystemExit('HOLD_NONROOT_SUPERVISOR_REQUIRED')
    try:
        if args.verify_only:
            admitted_ledger(args.ledger, args.ledger_identity)
            result = {'state': 'SCHEMA_VERIFIED_NO_ACTIVATION',
                      'authority_effect': 'NONE'}
        else:
            result = tick(args.ledger, args.ledger_identity,
                          args.ledger + '.supervisor.json', correction_interval=args.correction_interval)
        print(json.dumps(result, sort_keys=True, allow_nan=False))
    except Exception as error:
        code = str(error)
        if not code.startswith('HOLD_') or not code.replace('_', '').isalnum():
            code = 'HOLD_SUPERVISOR_TICK_FAILED'
        print(json.dumps({'state': code, 'authority_effect': 'NONE'}))
        raise SystemExit(2)


if __name__ == '__main__':
    main()
