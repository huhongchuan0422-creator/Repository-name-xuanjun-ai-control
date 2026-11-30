"""REAL HostProvenanceSource + HostPrincipalMapper through the shipped
consumer and the ORIGINAL development bootstrap entry (review-02aa5bce
section 6 corrective evidence, isolated OFFLINE fixture).

Not a fixture-lambda demonstration: this file instantiates the actual
host classes from task_center_provenance_source against SYNTHETIC
controlled data — a throwaway Ed25519 trust root and a 0600 provenance
config generated inside the test — and wires them through
launch.development_main -> GuardedProvenanceConsumer -> SessionStore ->
HTTP login. No production secrets, no network beyond the loopback test
server, no formal entry, no deployment. Reaching the real consumer here
proves the ORIGINAL interface composes end-to-end; it NEVER claims that
the live host has registered real principals (that stays the deployment
custody domain, review section 6).
"""
import contextlib
import hashlib
import http.client
import io
import json
import sqlite3
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from cryptography.fernet import Fernet
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

import task_center_app as app
import task_center_handoff_launch as launch
from host_principal_bindings import fingerprint_of, sign_principal_binding
from task_center_provenance_consumer import GuardedProvenanceConsumer
from task_center_provenance_source import HostPrincipalMapper, HostProvenanceSource
from task_supervisor import Supervisor

TENANT = 'tenant'
TASK = 'reviewfix3-bootstrap-assembly-fixture'
PRINCIPAL = {'username': 'dev', 'password': 'pw-dev', 'role': 'developer',
             'subject': 'host-developer', 'principal_id': 'developer-principal'}


class RealSourceAssemblyTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        # Synthetic trust root: generated here, lives only in this temp dir.
        self.private = Ed25519PrivateKey.generate()
        private_file = self.root / 'trust_root.key.pem'
        private_file.write_bytes(self.private.private_bytes(
            serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption()))
        private_file.chmod(0o600)
        self.anchor_file = self.root / 'trust_root.pub.pem'
        self.anchor_file.write_bytes(self.private.public_key().public_bytes(
            serialization.Encoding.PEM,
            serialization.PublicFormat.SubjectPublicKeyInfo))
        self.fingerprint = fingerprint_of(self.private.public_key())
        self.config_file = self.root / 'provenance.json'
        self.write_config()
        # Canonical ledger through the ORIGINAL supervisor route.
        self.db = str(self.root / 'canonical.sqlite')
        s = Supervisor(self.db)
        from reusable_task_gateway import GatewayKernel, TestTenantAuthority
        from reusable_scheduler_cli import demo_graph
        authority = TestTenantAuthority(
            b'0123456789abcdef0123456789abcdef')
        GatewayKernel(s, authority).register_graph(
            authority.issue('tenant', 'seed'), demo_graph('tenant'))
        s.close()

        def protected(name, raw):
            p = self.root / name
            p.write_bytes(raw)
            p.chmod(0o600)
            return str(p)
        cfg = protected('development.json', json.dumps(dict(
            schema_version=1, enabled=True, bindings=[],
            review_keyring_file=None,
            writer_context_file=None)).encode())
        self.args = ['--db', self.db, '--tenant', TENANT, '--enable-mcp',
                     '--mcp-development-config-file', cfg, '--port', '0',
                     '--external-origin', 'https://fixture.example',
                     '--test-authority-key-file', protected(
                         'authority', b'0123456789abcdef0123456789abcdef'),
                     '--model-master-key-file', protected(
                         'model', Fernet.generate_key())]

    def write_config(self, expires_offset=3600, sign=True):
        row = PRINCIPAL
        if sign:
            binding = sign_principal_binding(
                str(self.root / 'trust_root.key.pem'), row['role'],
                row['subject'], TENANT, row['principal_id'], TASK,
                time.time() + expires_offset)
        else:   # plain agent-name JSON: NOT an authenticated principal
            binding = {'kind': 'X', 'role': row['role'],
                       'subject': row['subject'], 'tenant_id': TENANT,
                       'principal_id': row['principal_id'], 'task_id': TASK,
                       'trust_root_fingerprint': self.fingerprint,
                       'expires_at': time.time() + 600}
        self.config_file.write_text(json.dumps({
            'kind': 'TC_HOST_PROVENANCE_CONFIG_V1', 'tenant_id': TENANT,
            'task_id': TASK, 'trust_root_fingerprint': self.fingerprint,
            'principals': [{'username': row['username'],
                'secret_sha256': hashlib.sha256(
                    row['password'].encode()).hexdigest(),
                'role': row['role'], 'binding': binding}]}))
        self.config_file.chmod(0o600)

    def real_pair(self):
        source = HostProvenanceSource(str(self.anchor_file),
                                      str(self.config_file))
        return source, HostPrincipalMapper(source)

    def make_formal(self):
        # Isolated fixture schema only (same UPDATE the existing bootstrap
        # fixture performs); not a live profile change or migration.
        with sqlite3.connect(self.db) as db:
            db.execute("UPDATE authority_runtime_profile SET profile='FORMAL'")

    def post_login(self, server, username, password, observed):
        def handle():
            thread = threading.Thread(target=server.handle_request)
            thread.start()
            c = http.client.HTTPConnection('127.0.0.1', server.server_port,
                                           timeout=5)
            try:
                c.request('POST', '/api/session/login', json.dumps(
                    {'username': username, 'password': password}),
                    {'Host': 'fixture.example',
                     'Origin': 'https://fixture.example',
                     'Content-Type': 'application/json'})
                r = c.getresponse()
                observed.append((r.status, json.loads(r.read())))
            finally:
                c.close()
                thread.join(5)
        handle()

    def test_launch_wires_the_real_classes_into_the_shipped_consumer(self):
        source, mapper = self.real_pair()
        # validate_source ADMITS by returning None (raises on refusal), the
        # original protocol gate the launch entry itself calls.
        self.assertIsNone(GuardedProvenanceConsumer.validate_source(
            source, mapper))
        captured = {}
        original_init = GuardedProvenanceConsumer.__init__

        def spy(self, sessions, src, mpr, *a, **k):
            captured['source'] = src
            captured['mapper'] = mpr
            return original_init(self, sessions, src, mpr, *a, **k)
        # The spy must be live while development_main constructs the
        # consumer (before the server entry), not only inside it. The
        # server entry itself is never served here (same containment the
        # original bootstrap fixtures use).
        def no_serve(server):
            return None
        with patch.object(app.TaskCenterHTTPServer, 'serve_forever', no_serve), \
                patch.object(GuardedProvenanceConsumer, '__init__', spy), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(launch.development_main(
                self.args, issuer='fixture-source', provenance_source=source,
                principal_mapper=mapper), 0)
        self.assertIsInstance(captured['source'], HostProvenanceSource)
        self.assertIsInstance(captured['mapper'], HostPrincipalMapper)

    def test_login_http_end_to_end_roles_come_from_the_signed_binding(self):
        self.make_formal()
        source, mapper = self.real_pair()
        observed = []

        def serve(server):
            self.post_login(server, PRINCIPAL['username'],
                            PRINCIPAL['password'], observed)
        with patch.object(app.TaskCenterHTTPServer, 'serve_forever', serve), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(launch.development_main(
                self.args, issuer='fixture-source', provenance_source=source,
                principal_mapper=mapper), 0)
        self.assertEqual([o[0] for o in observed], [200])
        self.assertEqual(observed[0][1]['principal_id'],
                         PRINCIPAL['principal_id'])   # from the attestation
        self.assertNotEqual(observed[0][1].get('roles'), None)

    def test_wrong_secret_is_refused_end_to_end(self):
        self.make_formal()
        source, mapper = self.real_pair()
        observed = []

        def serve(server):
            self.post_login(server, PRINCIPAL['username'], 'pw-wrong',
                            observed)
        with patch.object(app.TaskCenterHTTPServer, 'serve_forever', serve), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(launch.development_main(
                self.args, issuer='fixture-source', provenance_source=source,
                principal_mapper=mapper), 0)
        self.assertEqual([o[0] for o in observed], [401])

    def test_rotation_drops_liveness_and_unsigned_config_cannot_load(self):
        # (1) protected rotation between two logins: the second login is
        # refused because the durable file identity changed (live rotation
        # revocation, the ORIGINAL source semantics), not any fixture flag.
        self.make_formal()
        source, mapper = self.real_pair()
        observed = []

        def serve(server):
            self.post_login(server, PRINCIPAL['username'],
                            PRINCIPAL['password'], observed)
            self.write_config()          # rotation: new signatures/identity
            self.post_login(server, PRINCIPAL['username'],
                            PRINCIPAL['password'], observed)
        with patch.object(app.TaskCenterHTTPServer, 'serve_forever', serve), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(launch.development_main(
                self.args, issuer='fixture-source', provenance_source=source,
                principal_mapper=mapper), 0)
        self.assertEqual([o[0] for o in observed], [200, 401])
        # (2) plain agent-name JSON (no signature) cannot even construct
        # the real source: identity is the attestation, never a name.
        self.write_config(sign=False)
        with self.assertRaises(ValueError):
            HostProvenanceSource(str(self.anchor_file), str(self.config_file))


if __name__ == '__main__':
    unittest.main()
