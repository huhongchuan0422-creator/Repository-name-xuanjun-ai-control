import json
import sqlite3
import unittest
from types import SimpleNamespace

from cryptography.exceptions import InvalidTag

from scripts.community_project_validity import project_available


class ProjectValidityTest(unittest.TestCase):
    def setUp(self):
        database = sqlite3.connect(':memory:')
        self.addCleanup(database.close)
        database.execute('CREATE TABLE project_history(project,revision,payload)')
        payload = {
            'kind': 'COMMUNITY_PLATFORM_REALM',
            'source': 'OWNER_APPROVED_FIRST_INSTALL',
            'title': 'Fixture',
            'requirements': [],
            'authority_ref': 'fixture-original',
        }
        self.registration = {
            'id': 'fixture-mall', 'tenant': 'same-tenant', 'active': 1,
            'expires': 99, 'owner': 'system_community_platform', 'revision': 1,
            'payload': json.dumps(payload), 'authority_ref': 'fixture-original',
        }
        database.execute('INSERT INTO project_history VALUES (?,?,?)',
                         ('fixture-mall', 1, self.registration['payload']))
        self.center = SimpleNamespace(
            db=database, now=lambda: 100, decrypt=lambda value, label: value,
        )

    def test_original_internal_registration_remains_usable(self):
        self.assertTrue(project_available(self.center, self.registration, 'same-tenant'))

    def test_revocation_and_other_projects_are_denied(self):
        for changes in ({'active': 0}, {'tenant': 'foreign'},
                        {'id': 'different-project'}, {'owner': 'external-owner'},
                        {'revision': 2}, {'authority_ref': 'other-reference'}):
            with self.subTest(changes=changes):
                self.assertFalse(project_available(
                    self.center, dict(self.registration, **changes), 'same-tenant',
                ))

    def test_changed_invalid_or_external_registration_is_denied(self):
        for patch in ({'requirements': ['signed-contract']},
                      {'source': 'EXTERNAL_CONTRACT'}, {'kind': 'CUSTOMER_PROJECT'}):
            with self.subTest(patch=patch):
                payload = json.dumps(dict(json.loads(self.registration['payload']), **patch))
                self.center.db.execute('UPDATE project_history SET payload=?', (payload,))
                self.assertFalse(project_available(
                    self.center, dict(self.registration, payload=payload), 'same-tenant',
                ))
        self.center.db.execute('UPDATE project_history SET payload=?',
                               (self.registration['payload'],))

        def invalid_envelope(value, label):
            raise InvalidTag
        self.center.decrypt = invalid_envelope
        self.assertFalse(project_available(self.center, self.registration, 'same-tenant'))

    def test_unexpired_existing_external_registration_remains_usable(self):
        active = dict(self.registration, owner='external-owner', expires=101)
        self.assertTrue(project_available(self.center, active, 'same-tenant'))

