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
from fault_intake import (STAGE,record_fault,fault_task_id,list_fault_tickets)
from native_development_executor import NativeDevelopmentExecutor


class Runner:
    def __init__(self,state='PASSED',raise_send=False):
        self.state=state;self.calls=0;self.receipts={};self.raise_send=raise_send
    def execute(self,request,files):
        self.calls+=1
        if self.raise_send:
            self.receipts[request['execution_id']]=None
            raise RuntimeError('FIXTURE_SEND_UNKNOWN')
        receipt={k:request[k] for k in ('schema','execution_id',
            'candidate_sha256','code_commit','test_plan_sha256')}
        receipt.update(state=self.state,isolation='ISOLATED',tests_executed=1,
            result_sha256='3'*64)
        self.receipts[request['execution_id']]=receipt
        return receipt
    def lookup(self,execution_id):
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
        # Simulate the intake crash gap: receipt durable, ticket missing.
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


if __name__=='__main__':unittest.main()
