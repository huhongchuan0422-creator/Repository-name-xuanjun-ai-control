"""Exercise F platform reads over a real private Unix socket with fixture records."""
import json
import os
from pathlib import Path
import socket
import sqlite3
import tempfile
import threading
from types import SimpleNamespace as NS
import unittest
from unittest.mock import patch

from community_mall_settings_bridge import resolve_mall_grant, send_mall_settings, serve_mall_settings


class PlatformReadBridge(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.socket_path = str(Path(self.directory.name) / 'fixture.sock')
        self.db = sqlite3.connect(':memory:', check_same_thread=False)
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)
        self.db.executescript("""
            CREATE TABLE projects (id, tenant, owner, payload, authority_ref, active);
            CREATE TABLE orders (tenant_id, merchant_id, store_id, reference, amount_minor, currency, state);
            CREATE TABLE links (channel, subject_idx, project, user_id, payload, active);
        """)
        self.scope = dict(tenant_id='fixture', merchant_id='platform-love-mall', store_id='platform-love-mall')
        payload = json.dumps(dict(kind='COMMUNITY_PLATFORM_REALM', source='OWNER_APPROVED_FIRST_INSTALL',
                                  requirements=[], authority_ref='fixture-authority'))
        self.db.execute('INSERT INTO projects VALUES (?,?,?,?,?,1)',
                        ('f-test', 'fixture', 'system_community_platform', payload, 'fixture-authority'))
        for tenant, reference in [('fixture','F-100001'), ('outside','A-100001')]:
            self.db.execute("INSERT INTO orders VALUES (?,?,?,?,1000,'CNY','SUCCESS')",
                            (tenant,'platform-love-mall','platform-love-mall',reference))
        for project, user in [('f-test','mini-buyer'), ('foreign','other-buyer')]:
            self.db.execute("INSERT INTO links VALUES ('WECHAT_MINI','fixture',?,?,'',1)", (project,user))
        center = NS(db=self.db, decrypt=lambda data, label: data, idx=lambda key: key)
        runtime = NS(demo=NS(db=self.db), bindings={'fixture-principal':self.scope})
        identity = NS(center=center, runtime=runtime, scenes={
            'f-love-mall': {'project':'f-test', 'principal':'fixture-principal'},
        })
        commerce = NS(is_platform_mall=lambda project, scope: project=='f-test' and scope==self.scope)
        self.binding = NS(application=NS(identity=identity, commerce=commerce), settings_scene='f-love-mall')
        self.actor = dict(uid='root-fixture', kind='ROOT', project='web-fixture', tenant='web-tenant', revision=1)
        self.env = patch.dict(os.environ, {'F_MALL_READ_REALMS': json.dumps({
            'portal':['web-fixture','web-tenant'], 'mall':['f-test','fixture'],
        })})
        self.env.start()
        os.environ.pop('F_MALL_REFUND_REALMS', None)
        self.addCleanup(self.env.stop)

    def round_trip(self, actor, operation, params, *, peer_uid=None):
        try:
            os.unlink(self.socket_path)
        except FileNotFoundError:
            pass
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as listener:
            listener.settimeout(5)
            listener.bind(self.socket_path)
            listener.listen(1)
            failures = []
            def handle():
                try:
                    connection, _ = listener.accept()
                    with connection:
                        serve_mall_settings(connection, portal_uid=os.getuid() if peer_uid is None else peer_uid,
                                            resolve_grant=lambda _: None, binding=self.binding, scene='f-love-mall')
                except Exception as error:
                    failures.append(error)
            worker = threading.Thread(target=handle)
            worker.start()
            try:
                return send_mall_settings(self.socket_path, actor, operation, params, scene='f-love-mall')
            finally:
                worker.join(5)
                self.assertFalse(worker.is_alive())
                self.assertFalse(failures)

    def test_root_lists_only_matched_mall_orders_and_users(self):
        orders = self.round_trip(self.actor, 'mall_orders', {'after_id':0, 'status':'ALL'})
        self.assertEqual([item['reference'] for item in orders['records']], ['F-100001'])
        users = self.round_trip(self.actor, 'mall_customers', {'after_id':''})
        self.assertEqual([item['user_id'] for item in users['records']], ['mini-buyer'])
        self.assertFalse(users['records'][0]['profile_edit_allowed'])

    def test_wrong_realm_and_untrusted_peer_are_rejected(self):
        with self.assertRaises(PermissionError):
            self.round_trip(dict(self.actor, tenant='foreign'), 'mall_customers', {'after_id':''})
        with self.assertRaises(PermissionError):
            self.round_trip(self.actor, 'mall_orders', {'after_id':0, 'status':'ALL'}, peer_uid=os.getuid()+1)

    def test_read_mapping_does_not_authorize_refunds(self):
        self.assertIsNone(resolve_mall_grant(self.binding, self.actor['uid'], {}, portal=self.actor))
        self.assertIsNotNone(resolve_mall_grant(
            self.binding, self.actor['uid'], {}, portal=self.actor, read_only=True,
        ))

    def test_ordinary_actor_cannot_submit_platform_query(self):
        with self.assertRaises(PermissionError):
            send_mall_settings(self.socket_path, dict(self.actor, kind='MANAGER'),
                               'mall_orders', {'after_id':0, 'status':'ALL'}, scene='f-love-mall')
