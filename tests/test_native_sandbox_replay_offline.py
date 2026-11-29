"""Offline same-version capture + bounded failure-evidence retention (delta tests).

Synthetic contract/caller/data only. /usr/bin/bwrap is absent in this sandbox
(verified and asserted), so the recorded LIVE child shape (exit1/empty stdout/
audit markers absent, stderr hashed-then-dropped) is replayed by intercepting
ONLY the bwrap spawn: every /usr/bin/git call keeps using the REAL interpreter,
so the same-version execute() pre-send chain runs unchanged. Nothing here
executes candidate code, loads production config, or claims the live stderr;
offline evidence marks local behavior only.
"""
import hashlib
import os
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
sys.path.insert(0, str(ROOT / 'tests'))
import native_sandbox_runner as nsr
import test_native_sandbox_runner as entry

_REAL_POPEN = subprocess.Popen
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


class FakeProc:
    """Stands in for the bwrap child only; real Popen everywhere else."""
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
    def __init__(self, out=b'', err=b'', code=1, timeout=False):
        self.out, self.err, self.code, self.timeout = out, err, code, timeout
        self.spawned = 0
    def __call__(self, command, **kw):
        if isinstance(command, (list, tuple)) and command and command[0] == '/usr/bin/bwrap':
            self.spawned += 1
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
    def run_fake(self, child, expect='HOLD_NATIVE_TESTS_FAILED'):
        with patch('native_sandbox_runner.subprocess.Popen', child):
            with self.assertRaisesRegex(ValueError, expect):
                self.h.run_plan()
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
        # canonical ledger holds digests ONLY, never the stderr body:
        payloads = ' '.join(r[0] for r in self.h.s.db.execute(
            "SELECT payload_json FROM events WHERE kind LIKE 'SANDBOX%'"))
        self.assertNotIn('SYNTHETIC_OFFLINE_PROBE_NOT_LIVE_STDERR', payloads)
        # minimal persisted capture exists beside the ledger, mode-locked:
        err_file = self.evidence / (self.cid + '.stderr')
        out_file = self.evidence / (self.cid + '.stdout')
        self.assertEqual(err_file.read_bytes().decode(), SYNTH_TRACEBACK)
        self.assertEqual(out_file.read_bytes(), b'')
        self.assertEqual(oct(os.stat(err_file).st_mode & 0o777), '0o600')
        self.assertEqual(oct(os.stat(self.evidence).st_mode & 0o777), '0o700')
        # exact classification the live forensics could NOT produce:
        last = SYNTH_TRACEBACK.strip().splitlines()[-1]
        frame = [ln for ln in SYNTH_TRACEBACK.splitlines()
                 if ln.strip().startswith('File ')][-1]
        self.assertIn('SyntaxError', last)
        self.assertIn('/work/scripts/development_entry_intake.py', frame)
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
    def test_3_timeout_branch_retains_partial_streams_bounded(self):
        partial_out = b'XJ_FIXED_CALL_STARTED 1\n'
        partial_err = b'... partial traceback SYNTHETIC_TIMEOUT_EVIDENCE ...\n'
        child = ChildDispatcher(out=partial_out, err=partial_err, timeout=True)
        self.run_fake(child)
        detail = self.h.runner.status(self.cid)['result']['detail']
        self.assertEqual(detail['reason'], 'FIXED_PLAN_TIMEOUT')
        self.assertEqual((self.evidence / (self.cid + '.stderr')).read_bytes(), partial_err)
        self.assertEqual((self.evidence / (self.cid + '.stdout')).read_bytes(), partial_out)
    def test_4_environment_no_bwrap_is_FILE_NOT_FOUND_receipt_null_zero_evidence(self):
        # This sandbox's honest divergence from the live shape: with no
        # /usr/bin/bwrap the UNPATCHED execute() fails at the Popen call; the
        # generic handler records reason=FileNotFoundError, receipt=None
        # (lookup None => executor EFFECT_UNKNOWN), empty streams => NO
        # evidence directory. Live's shape (exit1/body hashed/dropped) differs;
        # offline runs can never be relabelled as the live stderr or root cause.
        self.assertFalse(os.path.exists('/usr/bin/bwrap'))
        with self.assertRaisesRegex(ValueError, 'EFFECT_UNKNOWN'):
            self.h.run_plan()
        status = self.h.runner.status(self.cid)
        self.assertEqual(status['state'], 'FAILED')
        self.assertEqual(status['result']['reason'], 'FileNotFoundError')
        self.assertIsNone(status['result']['receipt'])
        self.assertIsNone(self.h.runner.lookup(self.cid))
        self.assertFalse(self.evidence.exists())
    def test_5_retention_failure_cannot_alter_state_events_or_receipt(self):
        child = ChildDispatcher(out=b'', err=SYNTH_TRACEBACK.encode(), code=1)
        original = self.h.runner.evidence_dir
        self.h.runner.evidence_dir = '/proc/definitely-not-writable/x'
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


if __name__ == '__main__':
    unittest.main()
