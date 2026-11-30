"""Regression: launch.development_main must thread --db into native_sandbox.

Field gap (小维-01 21:29 static report, confirmed by isolated same-entry A/B):
configs carrying native_sandbox build the BubblewrapNativeRunner inside
load_host, whose ledger gate needs the real canonical db path; development_main
read --db for the app but never passed it, so the field entry failed with
EXISTING_CANONICAL_RUNNER_LEDGER_REQUIRED while task_center_first_claim
(register/claim) already passed db_path=args.db. Synthetic plan repo and temp
ledger only; no live TC, no formal entry, no bwrap execution, no deployment.
"""
import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tests'))

from cryptography.fernet import Fernet
import task_center_app as app
import task_center_handoff_launch as launch
from native_sandbox_runner import REPOSITORY, plan_manifest, digest
from task_supervisor import Supervisor
from task_center_mcp_development import load_host
from test_development_bootstrap_real_source_assembly import RealSourceAssemblyTests


class DevelopmentMainNativeSandboxDbPathTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        repo = self.root / 'planrepo'
        repo.mkdir()
        (repo / 'scripts').mkdir(); (repo / 'tests').mkdir()
        env = {'PATH': '/usr/bin:/bin', 'HOME': str(self.root),
               'GIT_CONFIG_GLOBAL': str(self.root / 'gc'), 'GIT_CONFIG_SYSTEM': '/dev/null',
               'GIT_AUTHOR_NAME': 'f', 'GIT_AUTHOR_EMAIL': 'f@f',
               'GIT_COMMITTER_NAME': 'f', 'GIT_COMMITTER_EMAIL': 'f@f'}
        def git(*a): subprocess.check_call(['/usr/bin/git', '-C', str(repo)] + list(a),
                                          stdout=subprocess.DEVNULL, env=env)
        git('init', '-q')
        git('remote', 'add', 'origin', 'https://github.com/' + REPOSITORY + '.git')
        for p in ('scripts/native_syntax_intake.py', 'scripts/native_syntax_gate.py',
                  'scripts/task_supervisor.py', 'scripts/development_entry_intake.py',
                  'tests/test_development_entry_intake.py'):
            (repo / p).write_text('# synthetic fixture blob\n')
        git('add', '-A'); git('commit', '-qm', 'fixture plan')
        self.commit = subprocess.check_output(
            ['/usr/bin/git', '-C', str(repo), 'rev-parse', 'HEAD']).decode().strip()
        self.plan = digest(plan_manifest(str(repo), self.commit, python_executable=sys.executable))
        self.db = str(self.root / 'canonical.sqlite')
        Supervisor(self.db).close()
        cfg = self.root / 'development.json'
        cfg.write_text(json.dumps({'schema_version': 1, 'enabled': True, 'bindings': [],
            'review_keyring_file': None, 'writer_context_file': None,
            'native_sandbox': {'repository_root': str(repo), 'base_commit': self.commit,
                               'test_plan_sha256': self.plan}}))
        cfg.chmod(0o600)
        self.cfg = str(cfg)
        self.a = RealSourceAssemblyTests(); self.a.setUp()
        self.addCleanup(self.a.doCleanups)
        self.args = ['--db', self.db, '--tenant', 'tenant', '--enable-mcp',
                     '--mcp-development-config-file', self.cfg, '--port', '0',
                     '--external-origin', 'https://fixture.example',
                     '--test-authority-key-file',
                     self.a.args[self.a.args.index('--test-authority-key-file') + 1],
                     '--model-master-key-file',
                     self.a.args[self.a.args.index('--model-master-key-file') + 1]]

    def run_entry(self, args=None):
        source, mapper = self.a.real_pair()
        def no_serve(server): return None
        with patch.object(app.TaskCenterHTTPServer, 'serve_forever', no_serve), \
                contextlib.redirect_stdout(io.StringIO()):
            return launch.development_main(args if args is not None else self.args,
                issuer='fixture-source', provenance_source=source, principal_mapper=mapper)

    def test_native_sandbox_config_reaches_the_entry_with_the_real_ledger(self):
        # Pre-fix this raised EXISTING_CANONICAL_RUNNER_LEDGER_REQUIRED at the
        # base f5a4284 tree (evidence-launch-delta/base-f5a4284-repro.log); the
        # threaded db_path is the only delta (fixed-wip-repro.log rc=0).
        self.assertEqual(self.run_entry(), 0)

    def test_loader_gate_still_fails_closed_without_the_ledger(self):
        # The fix only threads the existing argument through; it does not
        # weaken the runner's canonical-ledger gate: load_host on the same
        # native_sandbox config without db_path must keep refusing.
        with self.assertRaisesRegex(ValueError, 'EXISTING_CANONICAL_RUNNER_LEDGER_REQUIRED'):
            load_host(self.cfg)

    def test_first_claim_entry_unchanged_db_thread(self):
        # Same config through the register/claim CLI seam (already threaded):
        # construction succeeds there, proving the launch entry now matches it.
        host = load_host(self.cfg, db_path=self.db)
        self.assertIsNotNone(host)


if __name__ == '__main__':
    unittest.main()
