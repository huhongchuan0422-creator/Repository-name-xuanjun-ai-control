"""Delta tests: controlled NOT_SENT recovery of an already-committed intent.

Exactly the five checkpoint points, nothing else:
  1. first apply committed the canonical intent but failed pre-send (zero
     sandbox events, authoritative NOT_SENT); the SAME execution recovers once,
     same execution id, no second intent/candidate/claim.
  2. repeated recovery after the result exists is lookup-only and idempotent.
  3. SENT (sandbox intent committed), RUNNING and STOPPED_WITHOUT_RECEIPT are
     never re-sent.
  4. a recovery whose pre-send check still fails keeps zero sandbox events and
     zero execution receipt.
  5. concurrent recovery of the same execution starts exactly one send through
     the original BEGIN IMMEDIATE intent-before-spawn fence.
Synthetic ledger runner mirrors the real BubblewrapNativeRunner event schema
and fence; no real bwrap, no live identity; not production execution proof.
"""
import hashlib
import json
import os
import sqlite3
import sys
import threading
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'scripts'))
import test_mcp_development_bridge as bridge
from native_development_executor import NativeDevelopmentExecutor, digest
from task_supervisor import canonical


def _identity(pid):
    try:
        stat=Path('/proc/%d/stat'%pid).read_text()
        exe=str(Path('/proc/%d/exe').resolve(strict=False))
        return {'pid':pid,'pgid':os.getpgid(pid),'uid':os.getuid(),
            'start_ticks':stat.split(') ',1)[1].split()[19],'path':exe}
    except OSError:return None


DEAD={'pid':424242,'pgid':424242,'uid':0,'start_ticks':'1','path':'/nonexistent'}


class LedgerRunner:
    """Same canonical event schema and send fence as the real runner, synthetic body."""
    def __init__(self,db_path,mode='ok'):
        self.db_path=db_path;self.mode=mode;self.sends=0;self.calls=0
        self.barrier=None
        self.pending={}
    def _conn(self):
        db=sqlite3.connect('file:'+self.db_path+'?mode=rw',uri=True,timeout=5)
        db.row_factory=sqlite3.Row;return db
    def _event(self,db,task_id,attempt_id,cid,suffix,kind,payload):
        db.execute('INSERT INTO events VALUES (?,?,?,?,?,?,?,?)',
            (task_id,attempt_id,'development-execution:'+cid+suffix,kind,0,
             'ISOLATED_EXECUTION',digest(payload),canonical(payload)))
    def _receipt(self,request):
        receipt={k:request[k] for k in ('schema','execution_id','candidate_sha256',
            'code_commit','test_plan_sha256')}
        receipt.update(state='PASSED',isolation='ISOLATED',tests_executed=1,
            result_sha256='2'*64)
        return receipt
    def execute(self,request,files):
        self.calls+=1
        if self.barrier is not None:self.barrier.wait(5)
        cid=request['execution_id']
        if self.mode=='pre_send_fail':
            raise ValueError('SYNTHETIC_PRE_SEND_GIT_OBJECTS_MISSING')  # zero events
        db=self._conn()
        try:
            db.execute('BEGIN IMMEDIATE')
            prior=db.execute('SELECT 1 FROM events WHERE event_id=?',
                ('development-execution:'+cid+':sandbox-intent',)).fetchone()
            task=db.execute('''SELECT task_id,attempt_id FROM events
              WHERE event_id=? AND kind='DEVELOPMENT_EXECUTION_INTENT' ''',
              ('development-execution:'+cid+':intent',)).fetchone()
            if prior is not None:
                db.commit();db.close()
                return self.lookup(cid)      # fenced: never a second spawn
            self._event(db,task['task_id'],task['attempt_id'],cid,':sandbox-intent',
                'SANDBOX_INTENT',{'request_sha256':digest(request),
                'test_plan_sha256':request['test_plan_sha256']})
            db.commit()                       # intent durable BEFORE spawning
        except BaseException:
            db.rollback();db.close();raise
        db.close()
        self.sends+=1
        self.pending[cid]=request
        if self.mode=='sent_stop':
            raise ValueError('SYNTHETIC_CRASH_AFTER_SEND_INTENT')
        return self._spawn(cid)
    def _spawn(self,cid):
        # second phase uses a fresh connection; started/result commit atomically
        # enough for the fence (intent already durable)
        request=self.pending[cid];db=self._conn()
        task=db.execute('''SELECT task_id,attempt_id FROM events WHERE event_id=?''',
            ('development-execution:'+cid+':intent',)).fetchone()
        identity=DEAD if self.mode=='dead_start' else _identity(os.getpid())
        self._event(db,task['task_id'],task['attempt_id'],cid,':sandbox-started',
            'SANDBOX_STARTED',{'execution_id':cid,'process':identity,
            'controller_pid':os.getpid()})
        db.commit();db.close()
        if self.mode in ('running_stop','dead_start'):
            raise ValueError('SYNTHETIC_CRASH_AFTER_STARTED')
        receipt=self._receipt(request)
        db=self._conn()
        self._event(db,task['task_id'],task['attempt_id'],cid,':sandbox-result',
            'SANDBOX_RESULT',{'state':'PASSED','detail':{},'receipt':receipt})
        db.commit();db.close()
        return receipt
    def status(self,cid):
        db=self._conn()
        rows={}
        for row in db.execute('''SELECT kind,payload_json,evidence_ref FROM events
          WHERE event_id IN (?,?,?)''',tuple('development-execution:'+cid+x
          for x in (':sandbox-intent',':sandbox-started',':sandbox-result'))):
            payload=json.loads(row['payload_json'])
            if row['evidence_ref']!=digest(payload):
                raise ValueError('CANONICAL_SANDBOX_EVIDENCE_MISMATCH')
            rows[row['kind']]=payload
        db.close()
        done=rows.get('SANDBOX_RESULT');started=rows.get('SANDBOX_STARTED')
        if done:state=done['state']
        elif started:
            identity=_identity(started['process']['pid'])
            state='RUNNING' if identity==started['process'] else 'STOPPED_WITHOUT_RECEIPT'
        else:state='UNKNOWN' if rows else 'NOT_SENT'
        return {'execution_id':cid,'state':state,
            'result':done['receipt'] if done else None}
    def lookup(self,cid):return self.status(cid)['result']


class NotSentRecoveryTests(unittest.TestCase):
    def setUp(self):
        self.b=bridge.DevelopmentBridgeTests();self.b.setUp()
        self.source,self.payload=self.b.native_apply_host()
        self.runner=LedgerRunner(str(self.b.f.root/'ledger.sqlite'))
        self.b.host.native_executor=NativeDevelopmentExecutor(self.runner,'2'*64)
    def tearDown(self):self.b.tearDown()
    def apply(self):
        return self.b.call('developer-1','task_development_apply',request_id='native-run')
    def counts(self):
        db=self.b.f.s.db
        return (db.execute("SELECT count(*) FROM events WHERE kind='DEVELOPMENT_EXECUTION_INTENT'").fetchone()[0],
                db.execute("SELECT count(*) FROM events WHERE kind='DEVELOPMENT_EXECUTION'").fetchone()[0])
    def canonical_cid(self):
        return json.loads(self.b.f.s.db.execute('''SELECT payload_json FROM events
          WHERE kind='DEVELOPMENT_EXECUTION_INTENT' ''').fetchone()[0])['execution_id']
    def test_1_not_sent_recovers_same_execution_once(self):
        self.runner.mode='pre_send_fail'
        with self.assertRaises(ValueError):self.apply()
        self.assertEqual(self.counts(),(1,0))          # intent committed, no receipt
        self.assertEqual(self.runner.sends,0)          # authoritative zero sandbox events
        self.runner.mode='ok'
        result=self.apply()
        self.assertEqual(result['execution_state'],'TRUSTED_NATIVE_TESTS_PASSED')
        self.assertEqual(result['execution_receipt']['receipt']['execution_id'],
            self.canonical_cid())
        self.assertEqual(self.counts(),(1,1))          # no second intent, one execution
        self.assertEqual((self.runner.sends,self.runner.calls),(1,2))
    def test_2_repeated_recovery_is_idempotent(self):
        self.runner.mode='pre_send_fail'
        with self.assertRaises(ValueError):self.apply()
        self.runner.mode='ok'
        first=self.apply()
        again=self.apply()
        self.assertEqual(again['execution_receipt'],first['execution_receipt'])
        self.assertEqual(self.counts(),(1,1))
        self.assertEqual(self.runner.sends,1)          # lookup only, never a second send
    def test_3_sent_running_and_stopped_never_resend(self):
        for mode,expect in [('sent_stop','UNKNOWN'),('running_stop','RUNNING'),
                            ('dead_start','STOPPED_WITHOUT_RECEIPT')]:
            b=bridge.DevelopmentBridgeTests();b.setUp()
            try:
                b.native_apply_host()
                r=LedgerRunner(str(b.f.root/'ledger.sqlite'),mode=mode)
                b.host.native_executor=NativeDevelopmentExecutor(r,'2'*64)
                with self.subTest(mode=mode):
                    with self.assertRaises(ValueError):
                        b.call('developer-1','task_development_apply',request_id='native-run')
                    cid=json.loads(b.f.s.db.execute('''SELECT payload_json FROM events
                      WHERE kind='DEVELOPMENT_EXECUTION_INTENT' ''').fetchone()[0])['execution_id']
                    self.assertEqual(r.status(cid)['state'],expect)
                    calls,sends=r.calls,r.sends
                    with self.assertRaisesRegex(ValueError,'EFFECT_UNKNOWN'):
                        b.call('developer-1','task_development_apply',request_id='native-run')
                    self.assertEqual(r.calls,calls)    # lookup+status only, no execute
                    self.assertEqual(r.sends,sends)    # never a second spawn
                    self.assertEqual(b.f.s.db.execute(
                        "SELECT count(*) FROM events WHERE kind='DEVELOPMENT_EXECUTION'"
                        ).fetchone()[0],0)
            finally:b.tearDown()
    def test_4_recovery_pre_send_failure_still_zero_send(self):
        self.runner.mode='pre_send_fail'
        with self.assertRaises(ValueError):self.apply()
        with self.assertRaises(ValueError):self.apply()   # recovery fails again pre-send
        self.assertEqual(self.counts(),(1,0))
        self.assertEqual((self.runner.sends,self.runner.calls),(0,2))
        self.runner.mode='ok'
        self.assertEqual(self.apply()['execution_state'],'TRUSTED_NATIVE_TESTS_PASSED')
        self.assertEqual(self.runner.sends,1)
    def test_5_concurrent_recovery_starts_exactly_one_send(self):
        self.runner.mode='pre_send_fail'
        with self.assertRaises(ValueError):self.apply()   # intent committed, NOT_SENT
        self.runner.mode='ok'
        self.runner.barrier=threading.Barrier(2)          # racers meet at the fence
        results=[]
        def racer():
            try:results.append(self.apply()['execution_state'])
            except Exception as exc:results.append(str(exc))
        threads=[threading.Thread(target=racer) for _ in range(2)]
        for t in threads:t.start()
        for t in threads:t.join(15)
        self.assertEqual(self.runner.sends,1)             # exactly one sandbox start
        self.assertEqual(self.counts()[1],1)              # one execution receipt
        # The race winner completes; the loser hits the committed sandbox
        # intent fence and reconciles lookup-only: either the same passed
        # result (send finished first) or the honest unknown-effect hold. It
        # must never produce a second send or a different receipt.
        self.assertGreaterEqual(results.count('TRUSTED_NATIVE_TESTS_PASSED'),1)
        for row in results:
            self.assertTrue(row=='TRUSTED_NATIVE_TESTS_PASSED'
                or 'EFFECT_UNKNOWN' in row,row)


if __name__=='__main__':unittest.main()
