"""One new regression against ORIGINAL Supervisor events schema; no old suite rerun."""
from pathlib import Path
import io,json,sqlite3,subprocess,sys,types,unittest
R=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(R/'tests'),str(R/'scripts'),str(R/'producer-test-assets/deps')]
import test_status_canonical_receipt_delta as fixture
from task_supervisor import PERSISTENT_COLUMNS

class ActualEventsSchemaRegression(unittest.TestCase):
    def test_old_column_failure_and_corrected_handler_on_original_events_schema(self):
        f=fixture.StatusReceiptDelta('runTest');f.setUp();self.addCleanup(f.doCleanups)
        columns=tuple(row['name'] for row in f.db.execute('PRAGMA table_info(events)'))
        self.assertEqual(columns,PERSISTENT_COLUMNS['events'])
        self.assertIn('observed_at',columns);self.assertNotIn('created_at',columns)
        raw=subprocess.check_output(['git','-C',str(R),'show','28d66b20523fd2e2b0f95327f5ce8e2feb525514:scripts/task_center_development_receipt_readback.py'])
        old=types.ModuleType('old_receipt_projector');exec(compile(raw,'old_receipt_projector','exec'),old.__dict__)
        with self.assertRaisesRegex(sqlite3.OperationalError,'no such column: created_at'):
            old._project(f.db,'task-a','attempt-a',f.plan)
        self.assertEqual(old.project_status_receipt(f.db,'task-a','attempt-a',f.plan)['code'],'CANONICAL_RECEIPT_STORAGE_UNAVAILABLE')
        status,value=f.request();self.assertEqual(status,200)
        evidence=value['canonical_execution_evidence'];self.assertEqual(evidence['read_state'],'AVAILABLE')
        self.assertEqual(value['authority_state'],'VALID');self.assertEqual(value['canonical_task_state'],'RUNNING')
        self.assertEqual(len(evidence['receipt']),9);self.assertEqual(len(evidence['detail']),6)
        self.assertEqual(evidence['detail']['host_checks'],[True]*10)
        self.assertTrue(any('ORDER BY observed_at DESC,event_id DESC LIMIT 1' in sql for sql in f.trace))

if __name__=='__main__':
    output=io.StringIO();result=unittest.TextTestRunner(stream=output,verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(ActualEventsSchemaRegression))
    D=R.parents[1]/'tc-role-oauth-fix-20261205/status-observed-at-1343';D.mkdir(exist_ok=True)
    (D/'schema-regression.log').write_text(output.getvalue());print(output.getvalue());sys.exit(0 if result.wasSuccessful() else 1)
