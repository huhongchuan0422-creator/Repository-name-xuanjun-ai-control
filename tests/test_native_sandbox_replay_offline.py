"""Offline same-version capture + bounded failure-evidence retention (delta tests).

Synthetic contract/caller/data only; the bwrap spawn is intercepted with a
stub AND the two stdio TemporaryFiles are wrapped to RECORD every seek/read,
so tests assert stream-read behavior directly instead of depending on whether
the environment happens to have /usr/bin/bwrap. Nothing here executes
candidate code, loads production config, or claims the live stderr; offline
replay only marks local behavior, never the live root cause.
"""
import hashlib
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
sys.path.insert(0, str(ROOT / 'tests'))
import native_sandbox_runner as nsr
import test_native_sandbox_runner as entry

_REAL_POPEN = subprocess.Popen
_REAL_TF = tempfile.TemporaryFile
SYNTH_TRACEBACK = (
    'Traceback (most recent call last):\n'
    '  File "/harness.py", line 97, in <module>\n'
    '    audit=run_fixed_plan(vectors)\n'
    '  File "/harness.py", line 61, in run_fixed_plan\n'
    '    mod=load_candidate()\n'
    '  File "/work/scripts/development_entry_intake.py", line 1, in <module>\n'
    '    import json\n'
    'SyntaxError: SYNTHETIC_OFFLINE_PROBE_NOT_LIVE_STDERR\n')


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


class RecorderTf:
    def __init__(self, real, tag, log):
        self.real, self.tag, self.log = real, tag, log
    def seek(self, *a):
        self.log.append((self.tag, 'seek')); return self.real.seek(*a)
    def read(self, *a):
        self.log.append((self.tag, 'read')); return self.real.read(*a)
    def __enter__(self):
        self.log.append((self.tag, 'enter')); return self
    def __exit__(self, *a):
        r = self.real.__exit__(*a)
        if r is False or r is None:
            self.log.append((self.tag, 'exit'))
        return r
    def __getattr__(self, name):
        return getattr(self.real, name)


def instrument_tempfile(log):
    calls = [0]
    def factory(*a, **kw):
        calls[0] += 1
        tag = 'stdout' if calls[0] == 1 else 'stderr'
        log.append((tag, 'create'))
        return RecorderTf(_REAL_TF(), tag, log)
    return factory


class FakeProc:
    def __init__(self, spec, command, stdout, stderr):
        self.spec, self.command = spec, command
        self.stdout, self.stderr = stdout, stderr
        self.returncode = None
        self.pid = os.getpid()  # real identity so process_identity matches
    def communicate(self, input=None, timeout=None):
        self.stdout.write(self.spec.out)
        self.stderr.write(self.spec.err)
        self.stdout.flush(); self.stderr.flush()
        if self.spec.timeout:
            raise subprocess.TimeoutExpired(self.command, timeout or 0.1)
        self.returncode = self.spec.code
        return (None, None)
    def poll(self):return self.returncode
    def kill(self):pass
    def wait(self):return self.returncode


class ChildDispatcher:
    def __init__(self, out=b'', err=b'', code=1, timeout=False, raise_error=None):
        self.out, self.err, self.code, self.timeout = out, err, code, timeout
        self.raise_error = raise_error
        self.spawned = 0
    def __call__(self, command, **kw):
        if isinstance(command, (list, tuple)) and command and command[0] == '/usr/bin/bwrap':
            self.spawned += 1
            if self.raise_error is not None:
                raise self.raise_error
            return FakeProc(self, command, kw['stdout'], kw['stderr'])
        return _REAL_POPEN(command, **kw)   # git and everything else stay real


class OfflineReplayRetentionTests(unittest.TestCase):
    def setUp(self):
        # Reuse the ORIGINAL approved isolation entry fixture (synthetic db,
        # canonical contract/attempt/lease, real plan digest over same repo).
        self.h = entry.SandboxRunnerTests(
            'test_missing_canonical_intent_or_plan_mismatch_cannot_execute')
        self.h.setUp()
        self.addCleanup(self.h.doCleanups)
        from native_development_executor import digest
        self.cid = digest(self.h.candidate)
        self.evidence = Path(self.h.db).parent / '.native-execution-evidence'
        self.log = []
    def run_fake(self, child, expect='HOLD_NATIVE_TESTS_FAILED'):
        with patch('native_sandbox_runner.subprocess.Popen', child), \
             patch('native_sandbox_runner.tempfile.TemporaryFile',
                   instrument_tempfile(self.log)):
            with self.assertRaisesRegex(ValueError, expect):
                self.h.run_plan()
    def stream_reads(self):
        return [(t, o) for t, o in self.log if o in ('seek', 'read')]
    def test_1_live_shape_exit1_empty_stdout_records_failed_receipt_and_retains_body(self):
        child = ChildDispatcher(out=b'', err=SYNTH_TRACEBACK.encode(), code=1)
        self.run_fake(child)
        status = self.h.runner.status(self.cid)
        self.assertEqual(status['state'], 'FAILED')
        detail = status['result']['detail']
        self.assertEqual(detail['exit_code'], 1)
        self.assertEqual(detail['stdout_sha256'], sha(b''))       # stdout empty
        self.assertFalse(detail['boundaries_enforced'])           # markers absent
        self.assertFalse(detail['pure_contract_audited'])
        self.assertEqual(detail['stderr_sha256'], sha(SYNTH_TRACEBACK.encode()))
        # completed FAILED path: streams were ALREADY read by 6b8771b code
        # (one seek+read each) - the delta adds NO further reads:
        self.assertEqual(sorted(self.stream_reads()),
            sorted([('stdout', 'seek'), ('stdout', 'read'),
                    ('stderr', 'seek'), ('stderr', 'read')]))
        # canonical ledger holds digests ONLY, never the stderr body:
        payloads = ' '.join(r[0] for r in self.h.s.db.execute(
            "SELECT payload_json FROM events WHERE kind LIKE 'SANDBOX%'"))
        self.assertNotIn('SYNTHETIC_OFFLINE_PROBE_NOT_LIVE_STDERR', payloads)
        # bounded bodies persisted beside the ledger, mode-locked:
        err_file = self.evidence / (self.cid + '.stderr')
        out_file = self.evidence / (self.cid + '.stdout')
        self.assertEqual(err_file.read_bytes().decode(), SYNTH_TRACEBACK)
        self.assertEqual(out_file.read_bytes(), b'')
        self.assertEqual(oct(os.stat(err_file).st_mode & 0o777), '0o600')
        self.assertEqual(oct(os.stat(self.evidence).st_mode & 0o777), '0o700')
        # classification the live forensics could NOT produce:
        self.assertIn('SyntaxError', SYNTH_TRACEBACK.strip().splitlines()[-1])
        self.assertIn('/work/scripts/development_entry_intake.py',
            [ln for ln in SYNTH_TRACEBACK.splitlines() if ln.strip().startswith('File ')][-1])
    def test_1b_retained_and_hashed_bodies_are_bounded_prefix_never_full(self):
        big = b'Y' * 70000
        child = ChildDispatcher(out=b'', err=big, code=1)
        self.run_fake(child)
        detail = self.h.runner.status(self.cid)['result']['detail']
        prefix = big[:65537]
        self.assertEqual(detail['stderr_sha256'], sha(prefix))
        self.assertNotEqual(detail['stderr_sha256'], sha(big))  # NOT full-output proof
        retained = (self.evidence / (self.cid + '.stderr')).read_bytes()
        self.assertEqual(retained, prefix)
        self.assertEqual(len(retained), 65537)
    def test_2_recorded_result_replay_never_respawns_or_overwrites_evidence(self):
        child = ChildDispatcher(out=b'', err=SYNTH_TRACEBACK.encode(), code=1)
        self.run_fake(child)
        err_file = self.evidence / (self.cid + '.stderr')
        before = err_file.read_bytes()
        with patch('native_sandbox_runner.subprocess.Popen',
                   side_effect=AssertionError('MUST_NOT_RESPAWN')):
            with self.assertRaisesRegex(ValueError, 'HOLD_NATIVE_TESTS_FAILED'):
                self.h.run_plan()
        self.assertEqual(err_file.read_bytes(), before)   # retained bytes immutable
        self.assertEqual(child.spawned, 1)
    def test_3_timeout_branch_no_new_reads_no_persistence_original_result(self):
        partial_out = b'XJ_FIXED_CALL_STARTED 1\n'
        partial_err = b'... partial traceback SYNTHETIC_TIMEOUT_EVIDENCE ...\n'
        child = ChildDispatcher(out=partial_out, err=partial_err, timeout=True)
        self.run_fake(child)
        detail = self.h.runner.status(self.cid)['result']['detail']
        self.assertEqual(detail['reason'], 'FIXED_PLAN_TIMEOUT')   # 6b outcome kept
        self.assertEqual(self.h.runner.lookup(self.cid)['state'], 'FAILED')
        # timeout branch keeps 6b8771b byte-for-byte: stdout only seek+read,
        # stderr NEVER read (unprotected timeout stderr read reverted), and
        # NOTHING persisted on this path:
        self.assertEqual(self.stream_reads(),
            [('stdout', 'seek'), ('stdout', 'read')])
        self.assertFalse(self.evidence.exists())
    def test_4_generic_exception_no_new_reads_no_persistence_original_result(self):
        # Synthetic spawn failure (no dependency on the environment lacking
        # bwrap): generic except path must behave exactly as 6b8771b.
        child = ChildDispatcher(raise_error=FileNotFoundError('SYNTHETIC BWRAP ABSENT'))
        self.run_fake(child, expect='EFFECT_UNKNOWN')
        status = self.h.runner.status(self.cid)
        self.assertEqual(status['state'], 'FAILED')
        self.assertEqual(status['result']['reason'], 'FileNotFoundError')
        self.assertIsNone(status['result']['receipt'])
        self.assertIsNone(self.h.runner.lookup(self.cid))
        self.assertEqual(self.stream_reads(), [])      # zero new stream reads
        self.assertFalse(self.evidence.exists())       # zero persistence
    def test_5_retention_failure_cannot_alter_state_events_or_receipt(self):
        child = ChildDispatcher(out=b'', err=SYNTH_TRACEBACK.encode(), code=1)
        original = self.h.runner.evidence_dir
        # deterministic unwritable target: a path UNDER the ledger file itself
        self.h.runner.evidence_dir = str(self.h.db) + '/blocked-here'
        try:
            self.run_fake(child)
        finally:
            self.h.runner.evidence_dir = original
        detail = self.h.runner.status(self.cid)['result']['detail']
        self.assertEqual(detail['exit_code'], 1)          # FAILED recorded identically
        self.assertEqual(detail['stderr_sha256'], sha(SYNTH_TRACEBACK.encode()))
        self.assertFalse(self.evidence.exists())
    def test_6_receipt_and_digests_byte_identical_to_pre_retention_schema(self):
        # Same-version guarantee: retention adds NO fields to canonical events;
        # receipt/result digests are computed exactly as before.
        child = ChildDispatcher(out=b'', err=SYNTH_TRACEBACK.encode(), code=1)
        self.run_fake(child)
        receipt = self.h.runner.lookup(self.cid)
        self.assertEqual(set(receipt), {'schema', 'execution_id', 'candidate_sha256',
            'code_commit', 'test_plan_sha256', 'state', 'isolation', 'tests_executed',
            'result_sha256'})
        from native_development_executor import digest as d
        detail = self.h.runner.status(self.cid)['result']['detail']
        self.assertEqual(receipt['result_sha256'], d(detail))
        self.assertEqual(set(detail), {'exit_code', 'stdout_sha256', 'stderr_sha256',
            'host_checks', 'boundaries_enforced', 'pure_contract_audited'})


if __name__ == '__main__':
    unittest.main()
