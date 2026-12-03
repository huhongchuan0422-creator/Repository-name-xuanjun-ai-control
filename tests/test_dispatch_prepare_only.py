"""New preparation delta only; original six startup tests are not executed."""
import contextlib,hashlib,json,os,socket,sqlite3,stat,tempfile,threading,unittest
from pathlib import Path
from unittest.mock import patch
import test_identity_entry_dispatch_startup as inputs
import test_registered_dispatch as registered
from task_center_provenance_source import HostProvenanceSource,DevelopmentExecutorMapper
from task_center_mcp_development import load_host
from task_center_handoff_launch import load_config
from task_center_role_contract import RoleContractResolver
from task_center_mcp_dispatch_host import load_config as dispatch_config,check_existing_bindings
from reusable_task_gateway import TestOnlyExecutor

class PrepareOnlyDelta(unittest.TestCase):
    def test_original_generator_exports_consumable_inputs_with_no_server_or_task_start(self):
        calls=[]
        def forbidden(*a,**k):calls.append('FORBIDDEN_EFFECT');raise AssertionError('PREPARATION_MUST_NOT_START')
        with tempfile.TemporaryDirectory() as td:
            root=Path(td)/'new-private-preparation'
            with contextlib.ExitStack() as stack:
                for target in ('socket.socket','socket.create_connection','socket.getaddrinfo',
                               'threading.Thread.start','urllib.request.urlopen','subprocess.Popen',
                               'test_identity_entry_dispatch_startup.app.make_server',
                               'test_identity_entry_dispatch_startup.entry.main',
                               'test_identity_entry_dispatch_startup.IdentityEntryDispatchStartup.setUp',
                               'test_registered_dispatch.RegisteredDispatchTests.setUp',
                               'test_model_orchestration.ModelOrchestrationTests.setUp',
                               'model_orchestration.ModelScheduler.run_once'):
                    stack.enter_context(patch(target,side_effect=forbidden))
                stack.enter_context(patch.object(TestOnlyExecutor,'start',side_effect=forbidden))
                manifest=inputs.prepare_only(root,
                    entry_script='/opt/xuanjun-task-center-test/releases/1796312768-tc-startup-d30407b/scripts/task_center_development_identity_entry.py')
            self.assertFalse(calls);self.assertFalse(manifest['formal_identity'])
            self.assertFalse(manifest['task_start_performed']);self.assertNotEqual(manifest['prepared_task_state'],'STARTED')
            mapping=json.loads((root/'host-map.json').read_text())
            argv=json.loads((root/'startup-argv.json').read_text())
            self.assertEqual(argv[argv.index('--host')+1],'127.0.0.1')
            self.assertEqual(argv[argv.index('--port')+1],'0')
            self.assertNotIn('--allow-mcp-model-outbound',argv)
            self.assertTrue(Path(mapping['db']).is_relative_to(root/'data'))
            self.assertEqual(stat.S_IMODE(root.stat().st_mode),0o700)
            for row in manifest['files']:
                p=root/row['path'];self.assertEqual(stat.S_IMODE(p.stat().st_mode),0o600)
                self.assertEqual(hashlib.sha256(p.read_bytes()).hexdigest(),row['sha256'])
            for name in ('PREPARATION-MANIFEST.json','startup-argv.json','host-map.json'):
                self.assertEqual(stat.S_IMODE((root/name).stat().st_mode),0o600)
            # Original consumers, not launch/main/server: verify structure/bindings.
            source=HostProvenanceSource(mapping['anchor'],mapping['source'])
            development=load_host(mapping['development'],db_path=mapping['db'])
            mapper=DevelopmentExecutorMapper(source,development)
            self.assertEqual(mapper(source.verify_login('synthetic-dev','synthetic-password'))['roles'],['TASK_EXECUTOR'])
            host=load_config(mapping['host']);dispatch=dispatch_config(mapping['dispatch'])
            check_existing_bindings(mapping['db'],dispatch)
            with sqlite3.connect(mapping['db']) as db:
                db.row_factory=sqlite3.Row
                contract=RoleContractResolver(db,host['contracts'],host['intake_plans'])
                self.assertEqual(len(contract.contracts),1)
                # Prepared task is READY, not admitted to attempt-b yet. Preserve
                # the original guard; task start belongs to the later authorized phase.
                with self.assertRaisesRegex(ValueError,'TASK_CONTRACT_UNKNOWN'):
                    contract.resolve_planned('tenant-a','demo-b','attempt-b','developer','v1','free')
                for table in ('model_requests','model_assignments'):
                    self.assertEqual(db.execute('SELECT count(*) FROM '+table).fetchone()[0],0)
                session_table=db.execute("SELECT name FROM sqlite_master WHERE type='table' AND name='task_center_sessions'").fetchone()
                self.assertEqual(db.execute('SELECT count(*) FROM task_center_sessions').fetchone()[0] if session_table else 0,0)
                self.assertEqual(db.execute("SELECT count(*) FROM tasks WHERE state='STARTED'").fetchone()[0],0)
            for path,digest in manifest['dependency_source_files'].items():
                original=Path(inputs.__file__).resolve().parents[1]/path
                self.assertEqual(hashlib.sha256(original.read_bytes()).hexdigest(),digest)
            print('PREPARE_ONLY_TRACE '+json.dumps(dict(servers=0,worker=0,task_start=0,model_requests=0,
                production_signature=0,production_authorization=False,network=0,
                generated_files=len(manifest['files']),dependency_files=len(manifest['dependency_source_files']),
                prepared_task_state=manifest['prepared_task_state'],original_source_host_dispatch_consumed=True,
                cryptography=manifest['cryptography'])))

if __name__=='__main__':unittest.main()
