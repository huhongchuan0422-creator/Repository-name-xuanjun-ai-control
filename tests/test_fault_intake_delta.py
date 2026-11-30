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
import importlib.util
import json
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'scripts'))
import test_mcp_development_bridge as bridge
from fault_intake import (STAGE,fault_evidence_refs,fault_task_id,
    list_fault_tickets,mark_intake_pending,record_fault,
    reconcile_intake_pending)
from native_development_executor import NativeDevelopmentExecutor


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
        refs=['events:demo-b/attempt-b/development-execution:'+'1'*64,
              'native-execution-evidence/'+'2'*64+'.stderr']
        receipt=self.record(protected_refs=refs)
        self.assertEqual(receipt['dedup'],'CREATED')
        stored=fault_evidence_refs(self.s,receipt['fault_id'])
        self.assertEqual(stored['origin_task_id'],'demo-b')
        self.assertEqual(stored['origin_attempt_id'],'attempt-b')
        self.assertEqual(stored['version_ref'],'5'*40)   # readable value
        self.assertEqual(stored['protected_refs'],refs)
        self.assertEqual(stored['access_boundary']['origin_task_id'],'demo-b')
        self.assertEqual(stored['access_boundary']['rule'],
            'SAME_ORIGIN_TASK_AND_ATTEMPT_READBACK')
        # The canonical task row still carries digests only, unchanged shape.
        task=self.s._task(receipt['fault_id'])
        self.assertEqual(len(task['spec_sha256']),64)
        # Re-entry never writes a second reference row (INSERT OR IGNORE).
        self.record(protected_refs=refs)
        self.assertEqual(self.s.db.execute(
            "SELECT count(*) FROM events WHERE kind='FAULT_INTAKE_REFS'"
            ).fetchone()[0],1)

    def test_body_shaped_refs_rejected_without_pending(self):
        for bad in ({'a':'b'},['events:ok','log line with spaces'],
                    ['x'*161],['no\nnewline']):
            with self.assertRaisesRegex(ValueError,'FAULT_PROTECTED_REFS'):
                self.record(protected_refs=bad)
        # Input-shape rejection is not a lost ticket: no marker is written.
        self.assertEqual(self.s.db.execute(
            "SELECT count(*) FROM outbox").fetchone()[0],0)

    def test_non_safe_version_value_keeps_digest_and_marks_hash_only(self):
        receipt=self.record(version_ref='secret-bearing raw line')
        stored=fault_evidence_refs(self.s,receipt['fault_id'])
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
        refs=fault_evidence_refs(self.s,tickets[0]['fault_id'])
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


if __name__=='__main__':unittest.main()
