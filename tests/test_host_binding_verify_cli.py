"""Regression for the issuer CLI single-binding read-back dispatch.

The shipped attest-principal output previously never round-tripped through
this same CLI's verify command (a single HOST_PRINCIPAL_BINDING_V1 fell into
the caller-context branch: HOST_CALLER_FIELDS_EXACT). The fix dispatches on
the document's existing kind field only; verification rules, roles, tasks,
expiry, anchors and signatures are the unchanged verify_principal_binding.
Synthetic temp trust root in-process; no live issuer, key custody, network
or deployment.
"""
import contextlib
import io
import json
import tempfile
import time
import unittest
from pathlib import Path

import host_principal_bindings as hpb

TASK = 'tc-real-development-20261123-4d99c26f2b07'


class HostBindingVerifyCliTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name) / 'trustroot'
        self.root.mkdir(); self.root.chmod(0o700)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(hpb.main(['provision-trust-root', '--root-dir', str(self.root)]), 0)
        self.anchor = str(self.root / 'project_trust_root.pub.pem')
        self.key = str(self.root / 'project_trust_root.key.pem')

    def attest(self):
        binding = hpb.sign_principal_binding(self.key, 'developer', 'owner-hongchuan',
            'tenant-a', 'developer-principal', TASK, time.time() + 3600)
        path = self.root / 'binding.json'
        path.write_text(json.dumps(binding)); path.chmod(0o600)
        return str(path)

    def run_verify(self, binding_file, task=TASK):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = hpb.main(['verify', '--anchor-public-key-file', self.anchor,
                           '--task-id', task, '--binding-file', binding_file])
        return rc, out.getvalue(), err.getvalue()

    def test_attest_principal_output_round_trips_through_the_same_cli(self):
        rc, text, err = self.run_verify(self.attest())
        self.assertEqual(rc, 0, err)
        value = json.loads(text)
        self.assertEqual(value['kind'], 'HOST_PRINCIPAL_BINDING_V1')
        self.assertEqual(value['role'], 'developer')
        self.assertEqual(value['task_id'], TASK)
        self.assertEqual(value['principal_id'], 'developer-principal')
        self.assertIn('fingerprint', value)

    def test_tampered_wrong_task_and_expired_keep_existing_refusal_codes(self):
        original = json.loads(Path(self.attest()).read_text())
        for name, mutate, code in (
            ('bad', lambda v: v.update(signature='A' * 60 + '=='), 'HOST_PRINCIPAL_ATTESTATION_INVALID'),
            ('task', lambda v: v.update(task_id='other-task'), 'HOST_PRINCIPAL_TASK_SCOPE_MISMATCH'),
            ('expired', lambda v: v.update(expires_at=1000000000.0), 'HOST_PRINCIPAL_EXPIRY_INVALID')):
            path = self.root / ('neg-%s.json' % name)
            value = dict(original); mutate(value)
            path.write_text(json.dumps(value)); path.chmod(0o600)
            rc, _, err = self.run_verify(str(path))
            self.assertEqual(rc, 69)
            self.assertEqual(err.strip(), code)

    def test_caller_and_roles_documents_keep_original_branches(self):
        caller = hpb.sign_caller_context(self.key, 'trusted-host', 'run-1', 'session-1',
            'gateway-1', TASK, time.time() + 3600)
        path = self.root / 'caller.json'; path.write_text(json.dumps(caller)); path.chmod(0o600)
        rc, text, err = self.run_verify(str(path))
        self.assertEqual(rc, 0, err)
        self.assertEqual(json.loads(text)['kind'], 'HOST_CALLER_CONTEXT_V1')
        roles = {}
        for role, subject, principal in (('developer', 'owner-hongchuan', 'developer-principal'),
                ('independent-reviewer', 'rev-subj', 'reviewer-principal'),
                ('product-acceptance-ai', 'acc-subj', 'acceptor-principal')):
            roles[role] = hpb.sign_principal_binding(self.key, role, subject, 'tenant-a',
                principal, TASK, time.time() + 3600)
        path = self.root / 'roles.json'; path.write_text(json.dumps(roles)); path.chmod(0o600)
        rc, text, err = self.run_verify(str(path))
        self.assertEqual(rc, 0, err)
        self.assertEqual(sorted(json.loads(text)), sorted(hpb.ROLES))


if __name__ == '__main__':
    unittest.main()
