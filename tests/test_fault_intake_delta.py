"""Fault self-healing V1 intake delta tests (isolated synthetic fixtures).

Same-version boundaries exercised on the existing canonical routes:
  1. record_fault registers the ticket on the ORIGINAL Supervisor.register
     schema/transaction and the canonical row reads back the origin link,
     inherited routed owner/entry, version digest and spec digest.
  2. Same event (origin, attempt, kind, evidence digest) is idempotent:
     one row, EXISTING receipt, no second ticket; different evidence is a
     different ticket (no false merge).
  3. EXECUTION_UNKNOWN registers with RECONCILE_EFFECT_ONLY and never
     touches the origin task state, lease, fence or epoch.
  4. Claim stays on the original claim route: wrong owner/entry rejected,
     the routed candidate claims atomically, and the second concurrent
     writer is rejected (same task+stage single primary row).
  5. The real entry: native FAILED execution auto-registers exactly one
     ticket through dispatch; PASSED registers none; no instruction/version
     field is required to report (no artificial gate).
  6. Crash boundary (13:20): receipt durable + ticket lost -> re-drive
     re-attaches the ticket with zero extra runner.execute calls.
Not a real sandbox, not a real identity, not a formal registration proof.
"""
import hashlib
import importlib.util
import json
import os
import sqlite3
import sys
import tempfile
import time
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'scripts'))
import test_mcp_development_bridge as bridge
from fault_intake import (STAGE,fault_evidence_refs,fault_intake_source_sha256,
    fault_task_id,list_fault_tickets,mark_intake_pending,record_fault,
    reconcile_intake_pending)
from native_development_executor import NativeDevelopmentExecutor
from task_supervisor import Supervisor
from task_supervisor_runtime import tick


class Runner:
    def __init__(self,state='PASSED',raise_send=False):
        self.state=state;self.calls=0;self.receipts={};self.raise_send=raise_send
        self.raise_lookup=False;self.invalid_receipt=False
    def execute(self,request,files):
        self.calls+=1
        if self.raise_send:
            self.receipts[request['execution_id']]=None
            raise RuntimeError('FIXTURE_SEND_UNKNOWN')
        receipt={k:request[k] for k in ('schema','execution_id',
            'candidate_sha256','code_commit','test_plan_sha256')}
        receipt.update(state=self.state,isolation='ISOLATED',tests_executed=1,
            result_sha256='3'*64)
        if self.invalid_receipt:
            receipt['state']='MAYBE'
        self.receipts[request['execution_id']]=receipt
        return receipt
    def lookup(self,execution_id):
        if self.raise_lookup:raise RuntimeError('FIXTURE_LOOKUP_DOWN')
        value=self.receipts.get(execution_id)
        return value if value else None


class FaultIntakeBase(unittest.TestCase):
    def setUp(self):
        self.b=bridge.DevelopmentBridgeTests();self.b.setUp()
        self.s=self.b.f.s
        self.origin=self.s._task('demo-b')
    def tearDown(self):self.b.tearDown()
    def tickets(self):return list_fault_tickets(self.s,'demo-b')
    def record(self,**over):
        args={'task_id':'demo-b','attempt_id':'attempt-b',
            'kind':'EXECUTION_FAILED','owner':self.origin['owner'],
            'entry':self.origin['entry'],
            'evidence':{'source':'unit-fixture',
                'error_digest':'4'*64,'attempt':1},
            'version_ref':'5'*40}
        args.update(over);return record_fault(self.s,**args)


class FaultIntakeTests(FaultIntakeBase):
    def test_original_schema_transaction_and_canonical_readback(self):
        before=self.s.db.execute('SELECT count(*) FROM tasks').fetchone()[0]
        receipt=self.record(instruction_ref='om_x100b7fe44ecee0a4b05582e50d0ade4'
            ':'+'88a3'*16)
        self.assertEqual(receipt['dedup'],'CREATED')
        self.assertEqual(self.s.db.execute(
            'SELECT count(*) FROM tasks').fetchone()[0],before+1)
        task=self.s._task(receipt['fault_id'])
        self.assertEqual(task['parent_task_id'],'demo-b')
        self.assertEqual(task['stage'],STAGE)
        self.assertEqual((task['owner'],task['entry']),
            (self.origin['owner'],self.origin['entry']))
        self.assertEqual(receipt['fault_id'],task['task_id'])
        self.assertTrue(task['next_action'],'REPAIR_AND_RERUN')
        # Deterministic identity is recomputable from the same event only.
        self.assertEqual(receipt['fault_id'],fault_task_id('demo-b',
            'attempt-b','EXECUTION_FAILED',
            {'source':'unit-fixture','error_digest':'4'*64,'attempt':1}))
        self.assertEqual(self.tickets()[0]['fault_id'],receipt['fault_id'])

    def test_same_event_idempotent_different_event_distinct(self):
        first=self.record();second=self.record()
        self.assertEqual(first['fault_id'],second['fault_id'])
        self.assertEqual(second['dedup'],'EXISTING')
        self.assertEqual(len(self.tickets()),1)
        other=self.record(evidence={'source':'unit-fixture',
            'error_digest':'9'*64,'attempt':2})
        self.assertNotEqual(other['fault_id'],first['fault_id'])
        self.assertEqual(len(self.tickets()),2)

    def test_no_artificial_version_or_instruction_gate(self):
        receipt=self.record(version_ref=None,instruction_ref=None)
        self.assertEqual(receipt['dedup'],'CREATED')
        task=self.s._task(receipt['fault_id'])
        self.assertEqual(len(task['spec_sha256']),64)
        self.assertEqual(len(task['checkpoint_sha256']),64)

    def test_unknown_effect_registers_reconcile_only_and_leaves_origin(self):
        origin=self.s._task('demo-b')
        receipt=self.record(kind='EXECUTION_UNKNOWN')
        self.assertEqual(receipt['dedup'],'CREATED')
        self.assertEqual(self.s._task(receipt['fault_id'])['next_action'],
            'RECONCILE_EFFECT_ONLY')
        after=self.s._task('demo-b')
        for key in ('state','owner','entry','lease_id','fence','epoch',
                    'attempt_id'):
            self.assertEqual(after[key],origin[key])

    def test_original_claim_route_single_writer_role_isolation(self):
        receipt=self.record();fault_id=receipt['fault_id']
        with self.assertRaisesRegex(ValueError,'ASSIGNED_RESPONSIBILITY'):
            self.s.claim(fault_id,'attempt-x','wrong-owner',
                self.origin['entry'],'run-x','session-x','lease-x',1,1)
        claimed=self.s.claim(fault_id,'attempt-w',self.origin['owner'],
            self.origin['entry'],'run-w','session-w','lease-w',1,1)
        task=self.s._task(fault_id)
        self.assertEqual(task['state'],'RECEIVED')
        self.assertEqual(task['owner'],self.origin['owner'])
        with self.assertRaisesRegex(ValueError,'TASK_NOT_READY'):
            self.s.claim(fault_id,'attempt-z',self.origin['owner'],
                self.origin['entry'],'run-z','session-z','lease-z',2,2)


class FaultExecutorEntryTests(FaultIntakeBase):
    def setUp(self):
        super().setUp()
        self.source,self.payload=self.b.native_apply_host()
        self.runner=Runner()
        self.b.host.native_executor=NativeDevelopmentExecutor(self.runner,'2'*64)
    def apply(self):
        return self.b.call('developer-1','task_development_apply',
            request_id='native-run')

    def test_failed_execution_auto_registers_exactly_once(self):
        self.runner.state='FAILED'
        with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
            self.apply()
        tickets=self.tickets()
        self.assertEqual(len(tickets),1)
        self.assertEqual(tickets[0]['next_action'],'REPAIR_AND_RERUN')
        receipt=self.s.db.execute(
            "SELECT payload_json FROM events WHERE kind='DEVELOPMENT_EXECUTION'").fetchone()
        stored=json.loads(receipt[0])['receipt']
        self.assertEqual(stored['state'],'FAILED')
        # Re-entry of the same durable event: no duplicate, no second send.
        with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
            self.apply()
        self.assertEqual(len(self.tickets()),1)
        self.assertEqual(self.runner.calls,1)

    def test_passed_execution_registers_no_ticket(self):
        result=self.apply()
        self.assertEqual(result['execution_state'],'TRUSTED_NATIVE_TESTS_PASSED')
        self.assertEqual(self.tickets(),[])

    def test_crash_after_receipt_before_ticket_is_reconciled(self):
        self.runner.state='FAILED'
        with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
            self.apply()
        fault_id=self.tickets()[0]['fault_id']
        # Simulate the intake crash gap: receipt durable, ticket missing
        # (the ticket's own durable rows disappear together; FK order first).
        self.s.db.execute(
            "DELETE FROM events WHERE task_id=? AND kind='FAULT_INTAKE_REFS'",
            (fault_id,))
        self.s.db.execute("DELETE FROM tasks WHERE task_id=?",(fault_id,))
        self.s.db.commit()
        self.assertEqual(self.tickets(),[])
        with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
            self.apply()
        self.assertEqual(self.runner.calls,1)  # never re-executed
        tickets=self.tickets()
        self.assertEqual(len(tickets),1)       # ticket re-attached
        self.assertEqual(tickets[0]['fault_id'],fault_id)
        self.assertEqual(tickets[0]['state'],'READY')

    def test_send_exception_registers_reconcile_ticket_once(self):
        self.runner.raise_send=True
        with self.assertRaisesRegex(RuntimeError,'SEND_UNKNOWN'):
            self.apply()
        tickets=self.tickets()
        self.assertEqual(len(tickets),1)
        self.assertEqual(tickets[0]['next_action'],'RECONCILE_EFFECT_ONLY')
        self.assertEqual(self.runner.calls,1)  # intake never re-drives the send
        with self.assertRaisesRegex(ValueError,'EFFECT_UNKNOWN'):
            self.apply()
        self.assertEqual(len(self.tickets()),1)
        self.assertEqual(self.runner.calls,1)

    def test_intake_failure_cannot_change_original_outcome(self):
        import fault_intake
        self.runner.state='FAILED'
        original=fault_intake.record_fault
        def boom(*args,**kwargs):raise RuntimeError('FIXTURE_INTAKE_DOWN')
        fault_intake.record_fault=boom
        try:
            with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
                self.apply()
        finally:fault_intake.record_fault=original
        self.assertEqual(self.s.db.execute(
            "SELECT count(*) FROM events WHERE kind='DEVELOPMENT_EXECUTION'").fetchone()[0],1)
        # The durable receipt stays the source of truth; the later re-drive
        # attaches the ticket through the recovery seam.
        with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
            self.apply()
        self.assertEqual(len(self.tickets()),1)
        self.assertEqual(self.runner.calls,1)


class FaultHandoffRefTests(FaultIntakeBase):
    """Review fix 20261130 delta 1: durable safe references, not hash-only."""
    def test_protected_refs_attempt_and_version_are_handable(self):
        # Review round-3 contract (slice A): a structured coordinate
        # persists verbatim ONLY when the original trusted ledger read path
        # resolves it. The events: coordinate below is a REAL event row of
        # demo-b (read-only fact); the retained-evidence stream name lives
        # outside this component's ledger reads and therefore follows the
        # honest digest-only EVIDENCE_PENDING path — grammar is never
        # treated as trust, and the fault/handoff itself stays readable.
        real_event = self.s.db.execute(
            "SELECT task_id,attempt_id,event_id FROM events WHERE task_id="
            "'demo-b' AND attempt_id='attempt-b' AND event_id NOT LIKE "
            "'fault-intake%' LIMIT 1").fetchone()
        self.assertIsNotNone(real_event)   # fixture precondition
        events_ref = 'events:%s/%s/%s' % tuple(real_event)
        stream_ref = 'native-execution-evidence/' + '2' * 64 + '.stderr'
        receipt = self.record(protected_refs=[events_ref, stream_ref])
        self.assertEqual(receipt['dedup'], 'CREATED')
        # Review round-2: read-back is enforced against the canonical claim
        # coordinates (the origin row's durable attempt-b), not anonymous.
        stored = fault_evidence_refs(self.s, receipt['fault_id'], 'attempt-b')
        self.assertEqual(stored['origin_task_id'], 'demo-b')
        self.assertEqual(stored['origin_attempt_id'], 'attempt-b')
        self.assertEqual(stored['version_ref'], '5' * 40)   # readable value
        self.assertEqual(stored['protected_refs'], [events_ref])
        self.assertEqual([e['reason'] for e in
                          stored['pending_evidence_refs']],
                         ['REF_UNRESOLVED_COORDINATE'])
        self.assertEqual(stored['pending_evidence_refs'][0]['ref_sha256'],
                         hashlib.sha256(stream_ref.encode('utf-8')).hexdigest())
        self.assertTrue(stored['evidence_pending'])  # gap stays explicit
        self.assertEqual(stored['access_boundary']['origin_task_id'], 'demo-b')
        self.assertEqual(stored['access_boundary']['rule'],
            'SAME_ORIGIN_TASK_AND_ATTEMPT_READBACK')
        # The canonical task row still carries digests only, unchanged shape.
        task=self.s._task(receipt['fault_id'])
        self.assertEqual(len(task['spec_sha256']),64)
        # Re-entry never writes a second reference row (INSERT OR IGNORE).
        self.record(protected_refs=[events_ref, stream_ref])
        self.assertEqual(self.s.db.execute(
            "SELECT count(*) FROM events WHERE kind='FAULT_INTAKE_REFS'"
            ).fetchone()[0],1)

    def test_unlocatable_refs_register_with_pending_evidence(self):
        # Review round-2 delta (replaces the old raise-and-lose contract):
        # a locator that cannot be legitimately represented NEVER aborts
        # the intake. The fault registers; the reference survives as a
        # digest-only EVIDENCE_PENDING entry and is never persisted
        # verbatim. Only a non-list argument (API misuse, not a locator)
        # still fails closed - and even there the producer seam's
        # mark_intake_pending converges it instead of losing the fault.
        # Opaque credential-shaped strings (API tokens are pure
        # [A-Za-z0-9_-]): these passed the old charset whitelist verbatim.
        cred='Xk4mQ9vTz2LbN7rWy1Pd'   # 20 opaque alnum, <160
        jwt=('eyJhbGciOi'+'JSUzI1NiJ9'+'.'+'eyJzdWIiOi'+'IxMjM0In0'
             '.'+'dozjgNryP4J3jVmNHl0w')  # dot-separated base64ish blob
        for case,(bad,reason) in enumerate((
                [['x'*161],"REF_OVERSAFE_LENGTH"],
                [['log line with spaces'],"REF_NOT_SAFE_CHARSET"],
                [['no\nnewline'],"REF_NOT_SAFE_CHARSET"],
                [[cred],"REF_NON_STRUCTURED_LOCATOR"],
                [[jwt],"REF_NON_STRUCTURED_LOCATOR"])):
            receipt=self.record(protected_refs=bad,
                evidence={'source':'unit-fixture','case':'r2-%d'%case})
            self.assertEqual(receipt['dedup'],'CREATED')   # never lost
            stored=fault_evidence_refs(self.s,receipt['fault_id'],'attempt-b')
            self.assertEqual(stored['protected_refs'],[])
            self.assertTrue(stored['evidence_pending'])
            self.assertEqual(
                [e['reason'] for e in stored['pending_evidence_refs']],
                [reason])
            self.assertEqual(len(stored['pending_evidence_refs'][0]
                                 ['ref_sha256']),64)
            # Nothing unstructured reaches the durable payload verbatim.
            blob=json.dumps(stored)
            for leak in ('x'*161,cred,jwt,'log line','no\nnewline'):
                self.assertNotIn(leak,blob)
        # API misuse (protected_refs is not a list): explicit error, and no
        # marker is written by the direct call itself.
        with self.assertRaisesRegex(ValueError,'FAULT_PROTECTED_REFS'):
            self.record(protected_refs={'a':'b'},
                evidence={'source':'unit-fixture','case':'not-a-list'})
        self.assertEqual(self.s.db.execute(
            "SELECT count(*) FROM outbox WHERE delivered_at IS NULL"
            ).fetchone()[0],0)

    def test_non_safe_version_value_keeps_digest_and_marks_hash_only(self):
        receipt=self.record(version_ref='secret-bearing raw line')
        stored=fault_evidence_refs(self.s,receipt['fault_id'],'attempt-b')
        self.assertEqual(stored['version_ref'],'HASH_ONLY_NON_SAFE_SHAPE')
        self.assertEqual(len(stored['version_ref_sha256']),64)


class FaultPendingReconcileTests(FaultIntakeBase):
    """Review fix 20261130 delta 2: a failed intake is durable, never void."""
    def _pending(self):
        return self.s.db.execute(
            "SELECT * FROM outbox WHERE event_id LIKE 'fault-intake-pending:%'"
            ).fetchall()

    def test_register_failure_leaves_durable_pending_and_recovers_once(self):
        original=self.s.register
        def boom(*a,**k):raise RuntimeError('FIXTURE_LEDGER_BUSY')
        self.s.register=boom
        with self.assertRaises(RuntimeError):
            self.record()
        self.s.register=original
        rows=self._pending()
        self.assertEqual(len(rows),1)
        self.assertIsNone(rows[0]['delivered_at'])
        self.assertEqual(len(self.tickets()),0)
        recovered=reconcile_intake_pending(self.s)
        self.assertEqual(len(recovered),1)
        self.assertEqual(len(self.tickets()),1)
        # The marker is closed through the original delivery route.
        self.assertIsNotNone(self._pending()[0]['delivered_at'])
        # Idempotent second pass: no duplicate, origin untouched.
        origin=self.s._task('demo-b')
        self.assertEqual(reconcile_intake_pending(self.s),[])
        self.assertEqual(len(self.tickets()),1)
        after=self.s._task('demo-b')
        for key in ('state','owner','entry','lease_id','fence','epoch'):
            self.assertEqual(after[key],origin[key])

    def test_direct_marker_is_idempotent_and_cleared_by_later_success(self):
        args={'task_id':'demo-b','attempt_id':'attempt-b',
            'kind':'EXECUTION_UNKNOWN',
            'evidence':{'source':'unit-fixture','error_digest':'7'*64},
            'owner':self.origin['owner'],'entry':self.origin['entry']}
        first=mark_intake_pending(self.s,**args)
        second=mark_intake_pending(self.s,**args)
        self.assertEqual(first,second)          # one durable row only
        self.assertEqual(len(self._pending()),1)
        receipt=record_fault(self.s,**args)     # later real intake succeeds
        self.assertEqual(receipt['dedup'],'CREATED')
        self.assertIsNotNone(self._pending()[0]['delivered_at'])

    def test_reconcile_never_replays_and_survives_still_failing(self):
        args={'task_id':'demo-b','attempt_id':'attempt-b',
            'kind':'EXECUTION_UNKNOWN',
            'evidence':{'source':'unit-fixture','error_digest':'8'*64},
            'owner':self.origin['owner'],'entry':self.origin['entry']}
        mark_intake_pending(self.s,**args)
        original=self.s.register
        def boom(*a,**k):raise RuntimeError('FIXTURE_LEDGER_BUSY')
        self.s.register=boom
        self.assertEqual(reconcile_intake_pending(self.s),[])
        self.assertEqual(len(self._pending()),1)  # stays pending, retryable
        self.s.register=original
        self.assertEqual(len(reconcile_intake_pending(self.s)),1)
        self.assertEqual(len(reconcile_intake_pending(self.s)),0)
        self.assertEqual(len(self.tickets()),1)   # exactly one, never two


class FaultExecutorGapTests(FaultIntakeBase):
    """Review fix 20261130 delta 2 seams: lookup/status and invalid receipt."""
    def setUp(self):
        super().setUp()
        self.source,self.payload=self.b.native_apply_host()
        self.runner=Runner()
        self.b.host.native_executor=NativeDevelopmentExecutor(self.runner,'2'*64)
    def apply(self):
        return self.b.call('developer-1','task_development_apply',
            request_id='native-run')

    def test_invalid_receipt_registers_unknown_without_replay(self):
        self.runner.invalid_receipt=True
        with self.assertRaisesRegex(ValueError,
                'EXACT_TRUSTED_NATIVE_EXECUTION_RECEIPT_REQUIRED'):
            self.apply()
        tickets=self.tickets()
        self.assertEqual(len(tickets),1)
        self.assertEqual(tickets[0]['next_action'],'RECONCILE_EFFECT_ONLY')
        self.assertEqual(self.runner.calls,1)   # never re-driven

    def test_lookup_exception_preserves_error_and_records(self):
        self.runner.raise_send=True
        with self.assertRaisesRegex(RuntimeError,'SEND_UNKNOWN'):
            self.apply()
        self.runner.raise_lookup=True
        self.runner.receipts={}
        with self.assertRaisesRegex(RuntimeError,'LOOKUP_DOWN'):
            self.apply()
        self.assertEqual(self.runner.calls,1)   # lookup failure never reruns
        tickets=self.tickets()
        self.assertEqual(len(tickets),1)        # converges on the same event
        self.assertEqual(tickets[0]['next_action'],'RECONCILE_EFFECT_ONLY')

    def test_intake_failure_at_executor_seam_leaves_durable_pending(self):
        import fault_intake
        self.runner.state='FAILED'
        original=fault_intake.record_fault
        def boom(*args,**kwargs):raise RuntimeError('FIXTURE_INTAKE_DOWN')
        fault_intake.record_fault=boom
        try:
            with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
                self.apply()
        finally:fault_intake.record_fault=original
        rows=self.s.db.execute(
            "SELECT * FROM outbox WHERE event_id LIKE 'fault-intake-pending:%'"
            ).fetchall()
        self.assertEqual(len(rows),1)
        self.assertIsNone(rows[0]['delivered_at'])
        # Recovery converges: the unchanged re-drive seam attaches exactly
        # one ticket and closes the marker with zero extra execute calls.
        with self.assertRaisesRegex(ValueError,'HOLD_NATIVE_TESTS_FAILED'):
            self.apply()
        self.assertEqual(self.runner.calls,1)
        self.assertEqual(len(self.tickets()),1)
        self.assertIsNotNone(self.s.db.execute(
            "SELECT * FROM outbox WHERE event_id LIKE 'fault-intake-pending:%'"
            ).fetchone()['delivered_at'])


class FaultLocalExecutorEntryTests(unittest.TestCase):
    """Review fix 20261130 delta 3: adapter on the other existing producer
    entry (host local executor). Same canonical supervisor/ledger; proves the
    auto-registration and idempotence without touching git beyond fixture."""
    def setUp(self):
        self.lx=bridge.fixtures.LocalExecutorTests();self.lx.setUp()
        self.s=self.lx.s
    def tearDown(self):self.lx.tearDown()
    def test_syntax_reject_auto_registers_one_test_failed_ticket(self):
        rid=self.lx.proposal({'content':'def broken('})
        with self.assertRaisesRegex(ValueError,'SOURCE_SYNTAX_REJECTED'):
            self.lx.apply(rid)
        tickets=list_fault_tickets(self.s,'demo-b')
        self.assertEqual(len(tickets),1)
        self.assertEqual(tickets[0]['next_action'],'REPAIR_AND_RERUN')
        refs=fault_evidence_refs(self.s,tickets[0]['fault_id'],'attempt-b')
        self.assertEqual(refs['origin_attempt_id'],'attempt-b')
        self.assertEqual(refs['kind'],'TEST_FAILED')
        self.assertTrue(refs['version_ref'])  # readable base commit, not hash-only
        self.assertEqual(refs['access_boundary']['origin_task_id'],'demo-b')
        # Re-applying the same rejected bytes: one ticket, no duplicates.
        with self.assertRaisesRegex(ValueError,'SOURCE_SYNTAX_REJECTED'):
            self.lx.apply(rid)
        self.assertEqual(len(list_fault_tickets(self.s,'demo-b')),1)
        # The unchanged business outcome and repo state: base commit intact.
        self.assertEqual(self.lx.git('rev-parse','refs/heads/main'),
            self.lx.base)


class FaultReviewRound2Tests(FaultIntakeBase):
    """Review round-2 (review-afd22d8-20261130) slices, each first reproduced
    as the old artifact's proven defect, then exercised against the fix."""
    def _undelivered(self):
        return self.s.db.execute(
            "SELECT * FROM outbox WHERE event_id LIKE 'fault-intake-pending:%'"
            " AND delivered_at IS NULL").fetchall()

    def test_fabricated_attempt_is_recorded_not_forged(self):
        # Old defect: origin_attempt_id and the readback rule were labels —
        # any string passed, and the payload claimed an association that
        # no canonical evidence supported.
        receipt=self.record(attempt_id='attempt-ghost',
            evidence={'source':'unit-fixture','case':'ghost'})
        self.assertEqual(receipt['dedup'],'CREATED')      # fault never lost
        stored=fault_evidence_refs(self.s,receipt['fault_id'],'attempt-b')
        self.assertFalse(stored['origin_attempt_verified'])
        self.assertEqual(stored['access_boundary']['rule'],
            'REGISTERED_PENDING_ATTEMPT_ASSOCIATION')
        self.assertTrue(stored['evidence_pending'])
        # The real durable claim (origin row attempt-b, written by the
        # original claim route) verifies against existing evidence.
        ok=self.record(evidence={'source':'unit-fixture','case':'real'})
        stored=fault_evidence_refs(self.s,ok['fault_id'],'attempt-b')
        self.assertTrue(stored['origin_attempt_verified'])
        self.assertEqual(stored['access_boundary']['rule'],
            'SAME_ORIGIN_TASK_AND_ATTEMPT_READBACK')

    def test_reader_gate_is_canonical_claim_coordinates_only(self):
        import inspect
        # No owner/lease/token parameter exists, so a caller-supplied
        # identity cannot authenticate anything (冒认证 impossible by shape).
        self.assertEqual(
            set(inspect.signature(fault_evidence_refs).parameters),
            {'supervisor','fault_id','attempt_id'})
        receipt=self.record(protected_refs=[
            'events:demo-b/attempt-b/development-execution:'+'1'*64])
        self.assertIsNone(fault_evidence_refs(self.s,receipt['fault_id']))
        self.assertIsNone(fault_evidence_refs(
            self.s,receipt['fault_id'],'attempt-whoever'))
        # The origin task's durable claimed attempt (from the canonical
        # row) is a legitimate same-origin task-scoped reader.
        self.assertIsNotNone(fault_evidence_refs(
            self.s,receipt['fault_id'],'attempt-b'))
        # After the unchanged claim route, the ticket's own claimed attempt
        # reads; the pre-claim 'UNKNOWN' coordinate never does.
        self.s.claim(receipt['fault_id'],'attempt-w',self.origin['owner'],
            self.origin['entry'],'run-w','session-w','lease-w',1,1)
        self.assertIsNotNone(fault_evidence_refs(
            self.s,receipt['fault_id'],'attempt-w'))
        self.assertIsNone(fault_evidence_refs(self.s,receipt['fault_id'],
            'UNKNOWN'))
        # Review round-3 (slice C): the ORIGIN branch too — an unclaimed
        # task's placeholder 'UNKNOWN' is a public string, never reader
        # lineage. (Previously only the ticket branch was tested.)
        now=time.time()
        self.s.register(dict(task_id='gate-unclaimed',parent_task_id='p',
            stage='develop',owner='dev-role',entry='WORK',
            checkpoint_sha256='e'*64,spec_sha256='f'*64,
            next_action='KEEP_OR_RECONCILE_SAME_TASK',dependencies=[],
            completion_conditions=[],progress_deadline=now+2000,
            receipt_deadline=now+2000,started_deadline=now+2000,
            terminal_deadline=now+2000,handoff_deadline=now+2000),now=now)
        pending=self.record(task_id='gate-unclaimed',attempt_id='UNKNOWN',
            evidence={'source':'unit-fixture','case':'origin-unknown'})
        stored=fault_evidence_refs(self.s,pending['fault_id'],'UNKNOWN')
        self.assertIsNone(stored)      # UNKNOWN never authenticates a read
        refs=json.loads(self.s.db.execute(
            "SELECT payload_json FROM events WHERE task_id=? AND kind="
            "'FAULT_INTAKE_REFS'",(pending['fault_id'],)).fetchone()[0])
        self.assertFalse(refs['origin_attempt_verified'])
        self.assertEqual(refs['access_boundary']['rule'],
            'REGISTERED_PENDING_ATTEMPT_ASSOCIATION')
        # After the origin's FIRST real claim the same coordinates read
        # again — lineage, no re-execute, no second claim required.
        self.s.claim('gate-unclaimed','attempt-u1','dev-role','WORK',
            'run-u1','session-u1','lease-u1',1,1)
        self.assertIsNotNone(fault_evidence_refs(
            self.s,pending['fault_id'],'attempt-u1'))
        # Denied reads mutate nothing: the durable event row is intact
        # (scoped to THIS ticket; the added origin-UNKNOWN case has its own).
        self.assertEqual(self.s.db.execute(
            "SELECT count(*) FROM events WHERE kind='FAULT_INTAKE_REFS'"
            " AND task_id=?",(receipt['fault_id'],)
            ).fetchone()[0],1)

    def test_credential_shaped_locator_never_reaches_the_ledger(self):
        # Old defect: the charset whitelist persisted opaque token-shaped
        # strings verbatim into the durable reference map.
        cred='Xk4mQ9vTz2LbN7rWy1Pd'+'Tq8Zr3'
        receipt=self.record(protected_refs=[cred],
            evidence={'source':'unit-fixture','case':'cred-scan'})
        tables=[('tasks',),('events',),('outbox',),('writer_operations',)]
        blob=[]
        for name, in tables:
            for row in self.s.db.execute('SELECT * FROM %s'%name):
                blob.append(str(tuple(row)))
        joined=''.join(blob)
        self.assertNotIn(cred,joined)             # zero verbatim copies
        self.assertIn(receipt['fault_id'],joined) # the fault IS registered
        stored=fault_evidence_refs(self.s,receipt['fault_id'],'attempt-b')
        self.assertEqual(stored['protected_refs'],[])
        self.assertTrue(stored['evidence_pending'])

    def test_integrity_error_from_refs_route_still_leaves_pending(self):
        # Old defect: the dedicated `except sqlite3.IntegrityError: raise`
        # bypassed the pending marker entirely — an intake killed by an
        # IntegrityError on the refs/clear routes was silently lost.
        import fault_intake
        original=fault_intake._write_refs_event
        def boom(*a,**k):raise sqlite3.IntegrityError('FIXTURE_REFERENTS')
        fault_intake._write_refs_event=boom
        try:
            with self.assertRaises(sqlite3.IntegrityError):
                self.record(evidence={'source':'unit-fixture','case':'ie'})
        finally:
            fault_intake._write_refs_event=original
        self.assertEqual(len(self._undelivered()),1)   # durable, not void
        recovered=reconcile_intake_pending(self.s)
        self.assertEqual(len(recovered),1)
        self.assertEqual(len(self.tickets()),1)
        self.assertEqual(self._undelivered(),[])
        stored=fault_evidence_refs(self.s,recovered[0]['fault_id'],'attempt-b')
        self.assertIsNotNone(stored)                   # refs converged

    def test_transaction_gap_between_register_and_refs_recovers(self):
        # Old defect: register committed in its own transaction and the
        # refs event in a second one; a crash in between left a ticket
        # with no durable reference map and no marker to repair it.
        original=self.s.register
        def crash_after_commit(*a,**k):
            original(*a,**k);raise RuntimeError('FIXTURE_CRASH_IN_GAP')
        self.s.register=crash_after_commit
        try:
            with self.assertRaises(RuntimeError):
                self.record(evidence={'source':'unit-fixture','case':'gap'})
        finally:
            self.s.register=original
        self.assertEqual(len(self.tickets()),1)        # row durable
        self.assertIsNone(fault_evidence_refs(self.s,self.tickets()[0]
            ['fault_id'],'attempt-b'))                 # refs gap proven
        self.assertEqual(len(self._undelivered()),1)   # write-ahead marker
        recovered=reconcile_intake_pending(self.s)
        self.assertEqual(len(recovered),1)
        self.assertEqual(len(self.tickets()),1)        # never a second one
        self.assertIsNotNone(fault_evidence_refs(self.s,recovered[0]
            ['fault_id'],'attempt-b'))                 # gap closed
        self.assertEqual(self._undelivered(),[])

    def test_record_and_reconcile_race_converges_single_ticket(self):
        # Transaction competition across REAL separate connections (as a
        # restarted process and a live producer would collide): the
        # write-ahead marker + deterministic id + original PK/writer_scope
        # constraints converge on exactly one ticket.
        import threading
        path=str(self.b.f.root/'ledger.sqlite')
        ev={'source':'unit-fixture','case':'race'}
        out=[]
        def worker():
            s=Supervisor(path)
            try:
                out.append(record_fault(s,task_id='demo-b',
                    attempt_id='attempt-b',kind='EXECUTION_FAILED',
                    owner=self.origin['owner'],entry=self.origin['entry'],
                    evidence=dict(ev),version_ref='5'*40))
            except Exception as failure:out.append(failure)
            finally:s.close()
        threads=[threading.Thread(target=worker) for _ in range(2)]
        for th in threads:th.start()
        th2=threading.Thread(target=self._reconcile_worker)
        th2.start()
        for th in threads:th.join(timeout=30)
        th2.join(timeout=30)
        self.assertEqual([o for o in out if isinstance(o,Exception)],[])
        self.assertEqual(len(self.tickets()),1)
        self.assertEqual(self._undelivered(),[])
        self.assertEqual(len({o['fault_id'] for o in out}),1)
    def _reconcile_worker(self):
        # Review round-3: the race must actually include a CONCURRENT
        # reconcile pass (what a restarting supervisor does against a
        # live producer), not just a second record_fault.
        s=Supervisor(str(self.b.f.root/'ledger.sqlite'))
        try:
            mark_intake_pending(s,task_id='demo-b',attempt_id='attempt-b',
                kind='EXECUTION_FAILED',
                evidence={'source':'unit-fixture','case':'race'},
                owner=self.origin['owner'],entry=self.origin['entry'])
            reconcile_intake_pending(s)
        finally:s.close()


class FaultTickRecoveryTests(unittest.TestCase):
    """The ORIGINAL mechanical supervision entry (task_supervisor_runtime
    .tick — what the supervisor main() actually runs) consumes
    FAULT_INTAKE_PENDING by itself. Register-only; zero execute; UNKNOWN
    never replayed; crash/restart boundaries simulated on a real file
    ledger with a fresh connection (a new Supervisor == a restarted
    process for this code path)."""
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        os.chmod(self.temp.name,0o700)
        self.path=os.path.join(self.temp.name,'canonical.sqlite')
        self.now=time.time()
        self.s=Supervisor(self.path,clock=lambda:self.now)
        os.chmod(self.path,0o600)
        st=os.stat(self.path);self.identity='%d:%d'%(st.st_dev,st.st_ino)
        self.s.register(dict(task_id='tick-origin',parent_task_id='p',
            stage='develop',owner='dev-role',entry='WORK',
            checkpoint_sha256='a'*64,spec_sha256='b'*64,
            next_action='KEEP_OR_RECONCILE_SAME_TASK',dependencies=[],
            completion_conditions=[],progress_deadline=self.now+2000,
            receipt_deadline=self.now+2000,started_deadline=self.now+2000,
            terminal_deadline=self.now+2000,handoff_deadline=self.now+2000),
            now=self.now)
    def tearDown(self):
        self.s.close();self.temp.cleanup()
    def record(self,**over):
        args={'task_id':'tick-origin','attempt_id':'tick-origin',
            'kind':'EXECUTION_UNKNOWN','owner':'dev-role','entry':'WORK',
            'evidence':{'source':'tick-fixture','case':'crash'}}
        args.update(over)
        return record_fault(self.s,**args)
    def do_tick(self):
        return tick(self.path,self.identity,self.path+'.supervisor.json',
                    now=self.now)
    def fresh(self):
        self.s.close()
        self.s=Supervisor(self.path,clock=lambda:self.now)
        return self.s

    def test_tick_recovers_crash_marker_with_zero_execute(self):
        # Review round-3: the "zero execute" claim is now BOUND to the
        # actual executor and claim surfaces (any call raises the fixture
        # assertion) instead of an unattached local list.
        import native_development_executor as ndx
        from unittest.mock import patch
        def forbidden(*a,**k):
            raise AssertionError('tick recovery must not execute or claim')
        ev={'source':'tick-fixture','case':'crash'}
        with patch.object(ndx.NativeDevelopmentExecutor,'run',
                          side_effect=forbidden), \
             patch.object(ndx.NativeDevelopmentExecutor,'_execute',
                          side_effect=forbidden), \
             patch.object(Supervisor,'claim',autospec=True,
                          side_effect=forbidden):
            def boom(*a,**k):raise RuntimeError('FIXTURE_LEDGER_BUSY')
            self.s.register=boom
            try:
                with self.assertRaises(RuntimeError):
                    self.record(evidence=ev)
            finally:
                del self.s.register
            self.assertEqual(len(self.fresh().db.execute(
                "SELECT 1 FROM outbox WHERE event_id LIKE"
                " 'fault-intake-pending:%' AND delivered_at IS NULL").
                fetchall()),1)
            report=self.do_tick()          # the restarted process recovers
        self.assertEqual(report['fault_intake_recovery']['state'],
            'REGISTER_ONLY_NO_EXECUTION')
        self.assertEqual(report['fault_intake_recovery']['reconciled'],1)
        self.assertEqual(report['fault_intake_recovery']['source_sha256'],
            fault_intake_source_sha256())
        tickets=list_fault_tickets(self.fresh(),'tick-origin')
        self.assertEqual(len(tickets),1)
        # UNKNOWN stays reconcile-only: never replayed, never re-driven.
        self.assertEqual(tickets[0]['next_action'],'RECONCILE_EFFECT_ONLY')
        origin=self.s._task('tick-origin')
        self.assertEqual((origin['state'],origin['owner'],
            origin['lease_id']),('READY','dev-role','UNKNOWN'))
        second=self.do_tick()
        self.assertEqual(second['fault_intake_recovery']['reconciled'],0)
        self.assertEqual(len(list_fault_tickets(
            self.fresh(),'tick-origin')),1)   # idempotent, never doubled

    def test_tick_survives_still_failing_recovery_and_converges_later(self):
        # Review round-3: the failure is now ACTUALLY injected (the tick's
        # fresh connection keeps failing at the original register route),
        # the marker stays durable through the failing pass, and the later
        # healthy pass converges — previously the name claimed this and the
        # body never failed anything.
        import task_supervisor as ts
        mark_intake_pending(self.s,task_id='tick-origin',
            attempt_id='tick-origin',kind='EXECUTION_UNKNOWN',
            evidence={'source':'tick-fixture','case':'busy'},
            owner='dev-role',entry='WORK')
        original=ts.Supervisor.register
        def boom(*a,**k):raise RuntimeError('FIXTURE_LEDGER_BUSY')
        ts.Supervisor.register=boom
        try:
            report=self.do_tick()
        finally:
            ts.Supervisor.register=original
        self.assertEqual(report['fault_intake_recovery']['state'],
            'REGISTER_ONLY_NO_EXECUTION')   # tick survives the failing pass
        self.assertEqual(report['fault_intake_recovery']['reconciled'],0)
        self.assertEqual(len(self.fresh().db.execute(
            "SELECT 1 FROM outbox WHERE event_id LIKE"
            " 'fault-intake-pending:%' AND delivered_at IS NULL"
            " AND dead_lettered_at IS NULL").fetchall()),1)  # still durable
        report2=self.do_tick()               # healthy pass converges
        self.assertEqual(report2['fault_intake_recovery']['reconciled'],1)
        self.assertEqual(len(list_fault_tickets(
            self.fresh(),'tick-origin')),1)


if __name__=='__main__':unittest.main()
