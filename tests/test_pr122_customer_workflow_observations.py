"""Collector tests: real request-document end-to-end on invented environment facts.
Nothing here is a claim about the target host; the shapes come from the frozen
original fixture conventions of test_pr122_customer_workflow_request.py.
"""
import copy
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

from scripts import pr122_customer_release as release
from scripts import pr122_customer_workflow as workflow
from scripts import pr122_customer_workflow_request as request
from scripts import pr122_customer_workflow_observations as collector
from scripts import pr122_customer_runtime as runtime
from scripts.pr122_account_admission import approved_account_prepare as account
from scripts.pr122_customer_core import Denied, canonical, digest


def source_fixture():
    root = Path(release.__file__).resolve().parent.parent
    names = set(request.IMPLEMENTATIONS.values()) | {
        'scripts/' + name for name in (
            'pr122_customer_workflow_request.py', 'pr122_customer_workflow.py',
            'pr122_customer_workflow_operations.py', 'pr122_customer_preparation.py',
            'pr122_customer_runtime_stage.py', 'pr122_customer_workflow_apply.py',
            'pr122_customer_resume.py', 'pr122_customer_attempts.py',
            'pr122_customer_review.py', 'pr122_customer_profile.py')}
    files = {name: (root / name).read_bytes() for name in sorted(names)}
    manifest = {'source_commit': 'a' * 40, 'source_tree': 'b' * 40,
                'files': [{'path': name, 'size': len(raw), 'sha256': digest(raw)}
                          for name, raw in files.items()]}
    return manifest, canonical(manifest), files


def static_fixture(manifest, raw):
    static = {key: digest(('fixture ' + key).encode())
              for key in request.STATIC_FIELDS if key.endswith('_sha256')}
    static.update(source_commit=manifest['source_commit'], source_tree=manifest['source_tree'],
                  state='READONLY_PLAN', transaction=release.TXN, production_changes=0,
                  main_current='/offline/approved-current', manifest_sha256=digest(raw),
                  scope_sha256=digest(canonical(manifest['files'])),
                  nginx={'master': 'offline-master-identity',
                         'files': {'/offline/nginx.conf': digest(b'fixture nginx')}})
    return static


class FakeBootstrap:
    def __init__(self, control):
        self.CONTROL = Path(control)
        self.canonical = canonical
        self.sha = digest

    def read(self, path, mode=None):
        return Path(path).read_bytes()


class CollectorTests(unittest.TestCase):
    def setUp(self):
        self.manifest, self.raw, self.files = source_fixture()
        self.static = static_fixture(self.manifest, self.raw)
        self.root = Path(tempfile.mkdtemp(prefix='xj-pr122-collector-'))
        self.addCleanup(lambda: __import__('shutil').rmtree(self.root, ignore_errors=True))
        self.probe = self.root / 'probe-result.json'
        self.probe.write_bytes(canonical({'state': 'READONLY_OBSERVED_ACCOUNT_CREATION_HOLD'}))
        self.wheels = self.root / 'wheels'
        self.wheels.mkdir()
        self.wheel_shas = {}
        for name in ('cryptography.whl', 'cffi.whl', 'pycparser.whl'):
            body = ('fixture wheel ' + name).encode()
            (self.wheels / name).write_bytes(body)
            self.wheel_shas[name] = digest(body)
        control = self.root / 'readonly-bootstrap-20261017'
        control.mkdir()
        for name in ('plan.json', 'old-wrapper', 'old-sudoers'):
            (control / name).write_bytes(('fixture ' + name).encode())
        self.bootstrap = FakeBootstrap(control)
        self.fake_runtime = SimpleNamespace(
            FIXED_INTERPRETER=runtime.FIXED_INTERPRETER, FIXED_HOST=runtime.FIXED_HOST,
            INTERPRETER_SHA256=runtime.INTERPRETER_SHA256, WHEELS=self.wheel_shas,
            _runtime_tree=lambda root: {}, _root_chain=lambda p: None,
            _protected_bytes=lambda p: b'')
        self.fake_account = SimpleNamespace(
            ACCOUNT=account.ACCOUNT, PROPOSED_ARGV=account.PROPOSED_ARGV,
            ACCOUNT_RECEIPT=self.root / 'account-preparation-20261017',
            OS=lambda: SimpleNamespace(platform_preconditions=lambda: {'uid_min': 100}))
        self.fake_channel = SimpleNamespace(
            canonical=canonical, sha=digest,
            plan=lambda ignore_transaction=False, expected_zip_sha256=None:
                {'transaction': 'fixture', 'new': {'zip_sha256': expected_zip_sha256}})
        self.fake_release = SimpleNamespace(
            plan=self.plan_fixture,
            source=lambda folder: (self.manifest, self.raw, self.files),
            archive_binding=lambda folder, manifest, raw: self.static['artifact_tar_sha256'],
            CONFIG=release.CONFIG, TXN=release.TXN)
        self.venv = {'venv/bin/python': {'kind': 'file', 'mode': 0o755,
                                         'sha256': runtime.INTERPRETER_SHA256},
                     'venv/pyvenv.cfg': {'kind': 'file', 'mode': 0o644,
                                         'sha256': digest(b'fixture venv config')}}
        self.stdlib = {'/usr/lib/python3.11': {'os.py': digest(b'fixture stdlib')}}
        self.native = {'/usr/lib64/fixture-native.so': digest(b'fixture native')}

    def plan_fixture(self, folder, first_install=False):
        # Mirrors the release.plan contract: first_install refuses to report the
        # dynamic identity probes; the live form carries them.
        if first_install:
            return dict(self.static)
        return dict(self.static, isolated_python={'path': '/fixture/python'},
                    account_uid=601, account_gid=601)

    def collect(self, **overrides):
        args = dict(release_module=self.fake_release, runtime_module=self.fake_runtime,
                    account_module=self.fake_account, bootstrap_module=self.bootstrap,
                    channel_module=self.fake_channel, probe_receipt=self.probe,
                    wheel_directory=self.wheels, artifact_zip_sha256=digest(b'fixture zip'),
                    artifact_id=123, ci_run_id=456,
                    platform=lambda: {'uid_min': 100}, venv_tree=lambda: copy.deepcopy(self.venv),
                    stdlib=lambda: copy.deepcopy(self.stdlib), native=lambda: copy.deepcopy(self.native))
        args.update(overrides)
        reports = []
        return collector.collect('/offline/source', reports=reports, **args), reports

    def test_complete_target_facts_build_an_exact_request_candidate(self):
        observations, reports = self.collect()
        self.assertEqual(reports, [])
        result = request.make_request(self.manifest, self.raw, observations)
        self.assertEqual(result['missing_inputs'], [])
        self.assertEqual((result['state'], result['permission']), ('NOT_EXECUTABLE', 'NOT_GRANTED'))
        plan = result['plan_candidate']
        rows = plan['workflow_contract']['stages']
        self.assertEqual([row['stage'] for row in rows], list(workflow.STAGES))
        self.assertEqual(rows[0]['adopt_receipt_sha256'], digest(self.probe.read_bytes()))
        # Dynamic live fields are excluded from the static customer plan scope.
        self.assertNotIn('isolated_python', observations['inputs']['stages']['CUSTOMER_APPLY']['static_plan'])
        self.assertNotIn('account_uid', observations['inputs']['stages']['CUSTOMER_APPLY']['static_plan'])
        runtime_stage = observations['inputs']['stages']['RUNTIME']['runtime_template']
        self.assertIsNone(runtime_stage['account_uid'])
        self.assertEqual(runtime_stage['runtime_module_sha256'],
                         digest(self.files[request.IMPLEMENTATIONS['RUNTIME']]))
        self.assertTrue(request.validate_inputs(plan, result['inputs_candidate'], self.manifest, self.raw))

    def test_missing_environment_sections_stay_unknown_and_are_never_invented(self):
        gone = self.root / 'definitely-absent.json'
        observations, reports = self.collect(probe_receipt=gone,
                                             bootstrap_module=FakeBootstrap(self.root / 'absent-control'))
        missing = request.make_request(self.manifest, self.raw, observations)['missing_inputs']
        self.assertIn('inputs.stages.PROBE.receipt_sha256', missing)
        self.assertIn('inputs.stages.POLICY_RESTORE', missing)
        self.assertIsNone(observations['adopt_receipts']['PROBE'])
        self.assertTrue(all(row['state'] == 'HOLD' for row in reports))
        # The account one-shot adoption pin only appears with the real receipt file.
        self.assertIsNone(observations['adopt_receipts']['ACCOUNT'])
        (self.fake_account.ACCOUNT_RECEIPT).mkdir(exist_ok=True)
        marker = self.fake_account.ACCOUNT_RECEIPT / 'ACCOUNT_CREATED_VERIFIED_NO_RETRY.json'
        marker.write_bytes(canonical({'state': 'ACCOUNT_CREATED_VERIFIED_NO_RETRY'}))
        observations, _ = self.collect(probe_receipt=gone,
                                       bootstrap_module=FakeBootstrap(self.root / 'absent-control'))
        self.assertEqual(observations['adopt_receipts']['ACCOUNT'], digest(marker.read_bytes()))

    def test_failing_release_plan_still_collects_independent_facts(self):
        # 20261128-1542 fresh-host regression: the live-form plan needs the
        # protected venv (FileNotFoundError) and must not swallow the
        # independent account/platform/runtime/policy/artifact sections.
        def fail(folder, first_install=False):
            if first_install: raise FileNotFoundError(
                '/usr/local/lib/xuanjun-customer-runtime/venv/bin/python')
            raise FileNotFoundError('/usr/local/lib/xuanjun-customer-runtime/venv/bin/python')
        broken = SimpleNamespace(plan=fail, source=self.fake_release.source,
                                 archive_binding=self.fake_release.archive_binding,
                                 CONFIG=release.CONFIG, TXN=release.TXN)
        observations, reports = self.collect(release_module=broken)
        self.assertIsNone(observations['static_plan'])
        sections = [row['section'] for row in reports]
        self.assertIn('static_plan', sections)
        self.assertIn('customer_apply', sections)
        # Independent facts survived the plan HOLD.
        stages = observations['inputs']['stages']
        self.assertEqual(stages['ACCOUNT']['platform_sha256'], digest(canonical({'uid_min': 100})))
        self.assertEqual(stages['RUNTIME']['runtime_template']['source_commit'],
                         self.manifest['source_commit'])
        self.assertEqual(stages['RUNTIME']['runtime_template']['stdlib_trees'], self.stdlib)
        self.assertIsNotNone(stages['POLICY_RESTORE'])
        self.assertEqual(observations['artifact']['artifact_tar_sha256'],
                         self.static['artifact_tar_sha256'])
        self.assertIsNone(stages['CUSTOMER_APPLY'])
        missing = request.make_request(self.manifest, self.raw, observations)['missing_inputs']
        self.assertIn('static_plan', missing)
        self.assertIn('inputs.stages.CUSTOMER_APPLY', missing)
        self.assertNotIn('inputs.stages.ACCOUNT.platform_sha256', missing)
        self.assertNotIn('inputs.stages.RUNTIME', missing)
        self.assertIsNone(request.make_request(self.manifest, self.raw, observations)['plan_candidate'])

    def test_first_install_loop_never_calls_live_plan_form(self):
        calls = []
        def record(folder, first_install=False):
            calls.append(first_install)
            return self.plan_fixture(folder, first_install=first_install)
        stub = SimpleNamespace(plan=record, source=self.fake_release.source,
                               archive_binding=self.fake_release.archive_binding,
                               CONFIG=release.CONFIG, TXN=release.TXN)
        observations, reports = self.collect(release_module=stub)
        self.assertEqual(calls, [True])
        self.assertEqual(reports, [])
        self.assertEqual(observations['inputs']['stages']['CUSTOMER_APPLY'], {'static_plan': self.static})
        self.assertNotIn('isolated_python', observations['static_plan'])
        result = request.make_request(self.manifest, self.raw, observations)
        self.assertEqual(result['missing_inputs'], [])
        self.assertTrue(request.validate_inputs(result['plan_candidate'], result['inputs_candidate'],
                                                self.manifest, self.raw))

    def test_vendor_wheel_pin_mismatch_holds_the_runtime_section_only(self):
        bad = dict(self.wheel_shas)
        bad['cffi.whl'] = digest(b'substituted wheel')
        self.fake_runtime.WHEELS = bad
        observations, reports = self.collect()
        self.assertIsNone(observations['inputs']['stages']['RUNTIME'])
        self.assertIn('inputs.stages.RUNTIME',
                      request.make_request(self.manifest, self.raw, observations)['missing_inputs'])
        self.assertIn({'section': 'runtime', 'state': 'HOLD', 'reason': 'VENDOR_WHEEL_PIN'}, reports)

    def test_collector_emits_no_authority_signature_or_credential_keys(self):
        observations, _ = self.collect()
        banned = {'approval', 'approval_comment', 'review_comment', 'signature', 'command',
                  'operations', 'module', 'decision', 'issued_unix', 'expires_unix', 'token'}
        def inspect(value):
            if isinstance(value, dict):
                self.assertFalse(banned.intersection(value), value)
                for child in value.values(): inspect(child)
            elif isinstance(value, list):
                for child in value: inspect(child)
        inspect(observations)
        body = json.dumps(observations)
        self.assertNotIn('INSTALL_APPROVED', body)
        self.assertNotIn('AUDIT_PASS', body)


class ClosureTargetDeclaration(unittest.TestCase):
    """Delta-4 direct regression (20261129): the collector prepares the venv under a
    random /var/lib/pr122-runtime-closure-* root while protected_rebuild verifies
    _runtime_tree(PROTECTED_RUNTIME)==expected at the FIXED target. The declared
    closure must therefore be re-stated for the target path. Real venv builds,
    faithful walk stand-ins for the root-only helpers (no host paths touched).
    """

    def _walk(self, root):
        import stat
        root = Path(root)
        out = {}
        aliases = {'venv/bin/python3': 'python', 'venv/bin/python3.11': 'python', 'venv/lib64': 'lib'}
        for base, dirs, files in os.walk(root, followlinks=False):
            for name in sorted(dirs + files):
                p = Path(base) / name
                rel = str(p.relative_to(root))
                s = p.lstat()
                if stat.S_ISDIR(s.st_mode):
                    out[rel] = {'kind': 'directory', 'mode': stat.S_IMODE(s.st_mode)}
                elif stat.S_ISREG(s.st_mode):
                    out[rel] = {'kind': 'file', 'mode': stat.S_IMODE(s.st_mode), 'sha256': digest(p.read_bytes())}
                else:
                    self.assertEqual(os.readlink(p), aliases[rel])
                    out[rel] = {'kind': 'symlink', 'target': aliases[rel]}
        return out

    def _fake(self, target, recorded=None):
        def walk(root):
            tree = self._walk(root)
            if recorded is not None:
                recorded[str(root)] = copy.deepcopy(tree)
            return tree
        return SimpleNamespace(
            FIXED_INTERPRETER='/usr/bin/python3', PROTECTED_RUNTIME=Path(target),
            _runtime_tree=walk, _root_chain=lambda p: None,
            _protected_bytes=lambda p, limit=50000000, allow_declared_pyc=False: Path(p).read_bytes())

    def _prep_under(self, fake):
        real_mkdtemp = collector.tempfile.mkdtemp
        def fake_mkdtemp(**kw):
            # Each call returns a distinct random system-temp root, exactly like
            # the real /var/lib/pr122-runtime-closure-* preparation dirs.
            kw.pop('dir', None)
            return real_mkdtemp(**kw)
        try:
            collector.tempfile.mkdtemp = fake_mkdtemp
            return collector.temp_venv_tree(fake)
        finally:
            collector.tempfile.mkdtemp = real_mkdtemp

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix='xj-pr122-closure-'))
        self.addCleanup(lambda: __import__('shutil').rmtree(self.tmp, ignore_errors=True))

    def test_two_random_prep_roots_declare_the_same_fixed_target_closure(self):
        # Fixed-target semantics: real venv built at the target layout; two
        # different prepared roots must each declare exactly that tree.
        target = self.tmp / 'usr-local-sim' / 'xuanjun-customer-runtime'
        (target / 'venv').mkdir(parents=True)
        subprocess.run(['/usr/bin/python3', '-I', '-B', '-S', '-m', 'venv', '--copies',
                        '--without-pip', str(target / 'venv')], check=True, timeout=45,
                       env={'PATH': '/usr/bin:/bin', 'LANG': 'C', 'PYTHONDONTWRITEBYTECODE': '1'},
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        real = self._walk(target)
        self.assertGreater(len(real), 10)
        declared = self._prep_under(self._fake(target))
        self.assertEqual(declared, real)
        declared2 = self._prep_under(self._fake(target))
        self.assertEqual(declared2, declared)

    def test_content_drift_at_target_still_rejected(self):
        target = self.tmp / 'drift-target'
        (target / 'venv').mkdir(parents=True)
        subprocess.run(['/usr/bin/python3', '-I', '-B', '-S', '-m', 'venv', '--copies',
                        '--without-pip', str(target / 'venv')], check=True, timeout=45,
                       env={'PATH': '/usr/bin:/bin', 'LANG': 'C', 'PYTHONDONTWRITEBYTECODE': '1'},
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        declared = self._prep_under(self._fake(target))
        victim = target / 'venv' / 'bin' / 'activate.csh'
        original = victim.read_bytes()
        victim.write_bytes(original + b'#drift\n')
        try:
            self.assertNotEqual(self._walk(target), declared)
        finally:
            victim.write_bytes(original)
        self.assertEqual(self._walk(target), declared)

    def test_declared_digests_are_not_the_prep_path_digests(self):
        # The four path-embedded members must NOT keep their raw prepared-root
        # digests (that was the contract gap); path-independent members keep them.
        target = self.tmp / 'restate-target'
        (target / 'venv').mkdir(parents=True)
        subprocess.run(['/usr/bin/python3', '-I', '-B', '-S', '-m', 'venv', '--copies',
                        '--without-pip', str(target / 'venv')], check=True, timeout=45,
                       env={'PATH': '/usr/bin:/bin', 'LANG': 'C', 'PYTHONDONTWRITEBYTECODE': '1'},
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        recorded = {}
        declared = self._prep_under(self._fake(target, recorded))
        self.assertEqual(len(recorded), 1)
        raw = next(iter(recorded.values()))
        self.assertEqual(len(raw), len(declared))
        changed = {k for k in raw if raw[k]['kind'] == 'file' and raw[k]['sha256'] != declared[k]['sha256']}
        self.assertTrue({'venv/bin/activate', 'venv/bin/activate.csh', 'venv/bin/activate.fish',
                         'venv/pyvenv.cfg'} <= changed)
        for k, v in raw.items():
            if v['kind'] == 'file' and k not in changed:
                self.assertEqual(declared[k]['sha256'], v['sha256'])
            self.assertEqual(declared[k]['kind'], v['kind'])
            if 'mode' in v:
                self.assertEqual(declared[k]['mode'], v['mode'])
        # and the target-path re-statement equals the real target build exactly
        self.assertEqual(declared, self._walk(target))

if __name__ == '__main__':
    unittest.main()
