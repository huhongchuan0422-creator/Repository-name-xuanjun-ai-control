"""New execution delta only; callbacks are isolated, never live service calls."""
import threading
import unittest
from fault_intake import execute_fault_repairs, plan_fault_repairs


def point(key, resource=None, **kwargs):
    return dict(id=key, resources=[resource or key], authorized=True,
                rollback_ref='original-release:' + key, **kwargs)


def routes(apply=None, retest=None, rollback=None, **kw):
    return dict(apply=apply or (lambda: {'status': 'PASSED', 'changed': True}),
                retest=retest or (lambda: {'status': 'PASSED'}),
                rollback=rollback or (lambda: {'status': 'PASSED'}), **kw)


class RepairExecutionDelta(unittest.TestCase):
    def test_independent_actually_parallel_then_each_original_path_retested(self):
        barrier = threading.Barrier(2)
        seen = []
        def apply(key):
            barrier.wait(timeout=3)
            seen.append('apply-' + key)
            return {'status': 'PASSED', 'changed': True}
        handlers = {key: routes(apply=lambda k=key: apply(k),
                    retest=lambda k=key: (seen.append('retest-' + k) or
                                         {'status': 'PASSED'})) for key in ('a', 'b')}
        r = execute_fault_repairs([point('a'), point('b')], handlers)
        self.assertEqual(r['plan']['execution_order'], [['a', 'b']])
        self.assertTrue(all(x['status'] == 'PASSED' for x in r['items']))
        for key in ('a', 'b'):
            self.assertLess(seen.index('apply-' + key), seen.index('retest-' + key))
        self.assertEqual(r['overall'], 'NOT_ACCEPTED')

    def test_shared_state_serializes_and_dependency_reorders(self):
        seen = []
        items = [point('b', 'config', depends_on=['a']), point('a', 'config'),
                 point('c', 'config')]
        handlers = {key: routes(apply=lambda k=key: (seen.append(k) or
                       {'status': 'PASSED', 'changed': True})) for key in 'abc'}
        r = execute_fault_repairs(items, handlers)
        self.assertEqual(r['plan']['execution_order'], [['a'], ['b'], ['c']])
        self.assertEqual(seen, ['a', 'b', 'c'])

    def test_failure_does_not_stop_unrelated_branch_but_blocks_dependent(self):
        items = [point('bad'), point('good'), point('child', depends_on=['bad'])]
        r = execute_fault_repairs(items, {'bad': routes(apply=lambda: {'status': 'FAILED'}),
                                         'good': routes()})
        self.assertEqual([x['status'] for x in r['items']], ['FAILED', 'PASSED', 'NOT_RUN'])
        self.assertIn('DEPENDENCY_NOT_PASSED', r['items'][2]['reason'])

    def test_unknown_reconciles_before_retest_never_reapplies(self):
        seen = []
        def fn(name, result):
            return lambda: (seen.append(name) or result)
        h = routes(apply=fn('apply', {'status': 'UNKNOWN'}),
                   reconcile=fn('lookup', {'status': 'PASSED', 'changed': True}),
                   retest=fn('retest', {'status': 'PASSED'}))
        r = execute_fault_repairs([point('a')], {'a': h})
        self.assertEqual(seen, ['apply', 'lookup', 'retest'])
        self.assertEqual(r['items'][0]['status'], 'PASSED')

    def test_unknown_without_lookup_blocks_shared_not_independent(self):
        seen = []
        r = execute_fault_repairs([point('a', 'db'), point('b', 'db'), point('c')],
             {'a': routes(apply=lambda: {'status': 'UNKNOWN'}),
              'b': routes(apply=lambda: seen.append('ILLEGAL_REPLAY')),
              'c': routes()})
        self.assertFalse(seen)
        self.assertEqual([x['status'] for x in r['items']], ['UNKNOWN', 'NOT_RUN', 'PASSED'])
        self.assertIn('SHARED_EFFECT_RECONCILE_ONLY', r['items'][1]['reason'])

    def test_changed_point_failed_retest_rolls_back_then_retests(self):
        seen = []
        def retest():
            seen.append('retest')
            return {'status': 'FAILED' if len(seen) == 1 else 'PASSED'}
        def rollback():
            seen.append('rollback')
            return {'status': 'PASSED', 'evidence_ref': 'isolated:rollback'}
        r = execute_fault_repairs([point('a')], {'a': routes(retest=retest, rollback=rollback)})
        self.assertEqual(seen, ['retest', 'rollback', 'retest'])
        self.assertEqual(r['items'][0]['rollback']['status'], 'PASSED')
        self.assertEqual(r['items'][0]['status'], 'FAILED')
        self.assertEqual(r['overall'], 'NOT_ACCEPTED')

    def test_partial_failed_change_retested_and_unknown_rollback_not_success(self):
        h = routes(apply=lambda: {'status': 'FAILED', 'changed': True},
                   rollback=lambda: {'status': 'UNKNOWN'})
        r = execute_fault_repairs([point('a')], {'a': h})
        self.assertEqual(r['items'][0]['path_retest'], 'PASSED')
        self.assertEqual(r['items'][0]['status'], 'UNKNOWN')
        self.assertEqual(r['overall'], 'NOT_ACCEPTED')

    def test_exception_unknown_no_raw_exception_or_blind_rollback(self):
        def apply():
            raise RuntimeError('must-not-copy-raw-details')
        r = execute_fault_repairs([point('a')], {'a': routes(apply=apply)})
        self.assertEqual(r['items'][0]['status'], 'UNKNOWN')
        self.assertEqual(r['items'][0]['rollback']['status'], 'NOT_RUN')
        self.assertNotIn('must-not-copy', str(r))

    def test_outside_scope_does_not_run_and_completed_load_never_repeated(self):
        p = point('outside'); p['authorized'] = False
        loaded = point('loaded', observed_result={'status': 'PASSED',
                                                  'evidence_ref': 'reported:health200'})
        def forbidden():
            self.fail('no service load or outside-scope execution permitted')
        r = execute_fault_repairs([p, loaded], {'outside': routes(apply=forbidden),
                                               'loaded': routes(apply=forbidden)})
        self.assertEqual([x['status'] for x in r['items']], ['NOT_RUN', 'PASSED'])
        self.assertEqual(r['overall'], 'NOT_ACCEPTED')

    def test_whole_chain_requires_real_callback_not_step_success(self):
        items, h = [point('a')], {'a': routes()}
        r = execute_fault_repairs(items, h, chain_retest=lambda: {'status': 'FAILED'})
        self.assertEqual(r['overall'], 'NOT_ACCEPTED')
        r = execute_fault_repairs(items, h, chain_retest=lambda: {'status': 'PASSED'})
        self.assertEqual(r['overall'], 'PASSED')
        self.assertEqual(r['items'][0]['chain_retest'], 'PASSED')

    def test_unresolved_dependency_does_not_block_other_points(self):
        r = execute_fault_repairs([point('missing', depends_on=['unknown']), point('ok')],
                                   {'ok': routes()})
        self.assertEqual([x['status'] for x in r['items']], ['NOT_RUN', 'PASSED'])
        self.assertEqual(r['items'][0]['reason'], 'UNRESOLVED_DEPENDENCY')

    def test_two_reported_real_cases_replay_no_live_actions_or_reinstall(self):
        import json
        from pathlib import Path
        data = json.loads((Path(__file__).parent / 'fixtures' /
                           'fault_repair_owner_cases_20261204.json').read_text())
        def forbidden():
            self.fail('replay must not call live routes')
        handlers = {item['id']: routes(apply=forbidden) for item in data['items']}
        r = execute_fault_repairs(data['items'], handlers)
        rows = {item['id']: item for item in r['items']}
        self.assertEqual(rows['uk-code-health']['status'], 'PASSED')
        self.assertEqual(rows['uk-network']['status'], 'FAILED')
        self.assertEqual(rows['uk-vhost-upstream']['status'], 'NOT_RUN')
        self.assertEqual(rows['mcp-tc-load']['status'], 'PASSED')
        self.assertEqual(rows['mcp-oauth-probe']['status'], 'FAILED')
        self.assertEqual(rows['mcp-claimhost-binding']['status'], 'NOT_RUN')
        self.assertEqual(rows['mcp-tools-list']['status'], 'NOT_RUN')
        self.assertEqual(rows['uk-vhost-upstream']['order'], rows['mcp-tc-load']['order'])
        self.assertLess(rows['mcp-tc-load']['order'], rows['mcp-oauth-probe']['order'])
        self.assertLess(rows['mcp-oauth-probe']['order'], rows['mcp-claimhost-binding']['order'])
        self.assertEqual(r['overall'], 'NOT_ACCEPTED')
        self.assertTrue(all(x['chain_retest'] == 'NOT_RUN' for x in r['items']))

if __name__ == '__main__':
    unittest.main()
