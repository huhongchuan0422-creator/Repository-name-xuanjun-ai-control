"""Worker-side autonomous claim-target discovery over the real HTTP seam.

Reuses the unchanged test_mcp_canonical_claim_http harness (synthetic keys and
identities only; no live task, no production claim, no service started).
Proves: bound principal discovers its task id and pre-claim canonical state
without knowing the id out-of-band, the discovered id then claims through the
unchanged task_claim path, unbound principals neither see nor call the entry,
and the entry itself never mutates the ledger.
"""
import json
import unittest
import test_mcp_canonical_claim_http as fixture


class ClaimTargetsDiscoveryTests(unittest.TestCase):
    def setUp(self):
        self.f = fixture.ClaimHTTPTests()
        self.f.setUp()
        self.addCleanup(self.f.tearDown)

    def payload(self, name, args=None, token=None):
        status, value = self.f.rpc(name, args, token=token)
        self.assertEqual(status, 200, value)
        return json.loads(value['result']['content'][0]['text'])

    def test_discovery_then_claim_with_only_the_discovered_id(self):
        status, value = self.f.rpc()  # tools/list
        self.assertEqual(status, 200, value)
        tools = {x['name']: x for x in value['result']['tools']}
        self.assertIn('task_claim_targets', tools)
        self.assertEqual(tools['task_claim_targets']['inputSchema'],
                         {'type': 'object', 'properties': {}, 'required': [], 'additionalProperties': False})
        self.assertTrue(tools['task_claim_targets']['annotations']['readOnlyHint'])
        discovered = self.payload('task_claim_targets', {})
        self.assertEqual([t['task_id'] for t in discovered['targets']], ['demo-b'])
        self.assertEqual(discovered['targets'][0]['state'], 'READY')
        self.assertTrue(discovered['listing_grants_nothing'])
        self.assertEqual(discovered['next_action'], 'USE_TASK_CLAIM_WITH_A_LISTED_TASK_ID')
        # The worker now claims using the id it discovered itself; nothing here
        # was pre-seeded with the task id beyond the OAuth token identity.
        claimed = self.payload('task_claim', {'task_id': discovered['targets'][0]['task_id']})
        self.assertEqual(claimed['state'], 'RECEIVED')
        self.assertFalse(claimed['execution_started'])
        after = self.payload('task_claim_targets', {})
        self.assertEqual(after['targets'][0]['state'], 'RECEIVED')
        self.assertEqual(after['targets'], [self.payload('task_claim_status', {'task_id': 'demo-b'})])

    def test_discovery_is_read_only_and_idempotent(self):
        before = self.f.s.db.execute('SELECT count(*) FROM resource_claims').fetchone()[0]
        first = self.payload('task_claim_targets', {})
        second = self.payload('task_claim_targets', {})
        self.assertEqual(first, second)
        self.assertEqual(self.f.s._task('demo-b')['authority_state'], 'NONE')
        self.assertEqual(self.f.s.db.execute('SELECT count(*) FROM resource_claims').fetchone()[0], before)

    def test_read_only_scope_principal_can_discover_but_not_claim(self):
        read = self.f.token_for('developer', 'task:read')
        self.assertEqual(self.payload('task_claim_targets', {}, token=read)['targets'][0]['task_id'], 'demo-b')
        self.assertNotEqual(self.f.rpc('task_claim', {'task_id': 'demo-b'}, token=read)[0], 200)

    def test_unbound_principal_sees_nothing_and_cannot_call(self):
        qa = self.f.token_for('qa')
        status, value = self.f.rpc(token=qa)
        self.assertEqual(status, 200, value)
        self.assertNotIn('task_claim_targets', {x['name'] for x in value['result']['tools']})
        self.assertNotEqual(self.f.rpc('task_claim_targets', {}, token=qa)[0], 200)

    def test_exact_empty_arguments_required(self):
        for args in ({'task_id': 'demo-b'}, {'extra': 1}, None):
            self.assertNotEqual(self.f.rpc('task_claim_targets', args)[0], 200)
        self.assertEqual(self.f.s._task('demo-b')['authority_state'], 'NONE')


if __name__ == '__main__':
    unittest.main()
