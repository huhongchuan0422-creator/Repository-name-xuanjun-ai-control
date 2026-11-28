"""Direct tests for the offline native_source projection tool; no network."""
import hashlib
import json
import os
import stat
import tempfile
import unittest

from development_entry_intake import validate_event
from native_source_project import (MAX_FILE_BYTES, build_event,
                                   find_producer_receipt, project)

OWNER = 'xuanjun-owner'
REPO = OWNER + '/xuanjun-ai-control'
TASK = 'tc-real-development-20261123-4d99c26f2b07'
ATTEMPT = 'attempt-cc32943d'
REQUEST = 'tc-real-apply-20261128-1'
PR = 17
COMMENT_ID = 300001
SPEC = '4' * 64
CHECKPOINT = 'b' * 64
BASE = '7' * 40
COMMIT = '3' * 40


def marker_payload(**over):
    value = dict(schema=1, entry='WORK', execution_path='WORK_NATIVE',
        task_id=TASK, spec_sha256=SPEC, checkpoint_sha256=CHECKPOINT,
        target_repository=REPO, target_base_sha=BASE, code_commit=COMMIT,
        event='CODE_READY', attempt_id=ATTEMPT, lease_id='lease-923872f9',
        fence=1, epoch=1, caller_id='caller-1', run_id='run-1',
        session_id='session-1', gateway_id='gateway-1',
        lock_provider_id='provider-1')
    value.update(over)
    return value


def entry_body(payload=None):
    return ('Task continuation intake.\n<!-- XJ_DEV_ENTRY %s -->\n'
            % json.dumps(marker_payload() if payload is None else payload,
                         sort_keys=True))


class FakeGitHub:
    def __init__(self, comment_body=None, issue_is_pr=True, receipts=None,
                 comment_owner=OWNER, full_name=None):
        self.payload = {'full_name': full_name or REPO}
        self.issue = {'number': PR, 'user': {'login': OWNER}}
        if issue_is_pr:
            self.issue['pull_request'] = {'url': 'https://x/pull/%d' % PR}
        self.comment = {'id': COMMENT_ID,
            'issue_url': 'https://api.github.com/repos/%s/issues/%d' % (REPO, PR),
            'user': {'login': comment_owner},
            'body': entry_body(comment_body)}
        self.receipts = receipts

    def _default_receipts(self):
        return [{'user': {'login': 'github-actions[bot]'},
                 'body': '<!-- XJ_DEV_ENTRY_RECEIPT %s -->\n::SKIP_COMPLETION::'
                         % json.dumps(validate_event(
                            self.event(), REPO, OWNER,
                            {'task_id': TASK, 'pull_request_number': PR}),
                            sort_keys=True)}]

    def event(self):
        return build_event(self, REPO, PR, COMMENT_ID, OWNER)

    def __call__(self, url):
        prefix = 'https://api.github.com/repos/' + REPO
        if url == prefix:
            return self.payload
        if url == prefix + '/issues/' + str(PR):
            return self.issue
        if url == prefix + '/issues/comments/' + str(COMMENT_ID):
            return self.comment
        if url.startswith(prefix + '/issues/' + str(PR) + '/comments?'):
            batch = ([self.comment] + (self.receipts
                if self.receipts is not None else self._default_receipts()))
            return batch if '&page=1' in url else []
        raise AssertionError('unexpected fetch ' + url)


class ProjectionTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.out = os.path.join(self.dir.name, 'native-source.json')
        self.addCleanup(self.dir.cleanup)

    def read(self):
        with open(self.out, 'r') as stream:
            return json.load(stream)

    def test_projects_validated_real_event_entry(self):
        summary = project(self.out, REQUEST, REPO, OWNER,
            {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
            fetch=FakeGitHub(), expect={'code_commit': COMMIT})
        self.assertEqual(summary['state'], 'PROJECTED')
        self.assertEqual(summary['source_comment_id'], COMMENT_ID)
        entry = self.read()[TASK][ATTEMPT][REQUEST]
        self.assertEqual(set(entry),
            {'event', 'control_repository', 'trusted_owner', 'destination'})
        self.assertEqual(entry['destination'],
            {'task_id': TASK, 'pull_request_number': PR})
        revalidated = validate_event(entry['event'],
            entry['control_repository'], entry['trusted_owner'],
            entry['destination'])
        self.assertEqual(revalidated['code_commit'], COMMIT)
        self.assertEqual(revalidated['event'], 'CODE_READY')
        info = os.lstat(self.out)
        self.assertEqual(stat.S_IMODE(info.st_mode), 0o600)
        self.assertEqual(info.st_nlink, 1)
        from secure_file_input import read_owned_secret_file
        with open(self.out) as stream:
            self.assertEqual(read_owned_secret_file(self.out, 'X'), stream.read())
        again = project(self.out, REQUEST, REPO, OWNER,
            {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
            fetch=FakeGitHub())
        self.assertEqual(again['state'], 'UNCHANGED')
        with open(self.out, 'rb') as stream:
            before = stream.read()
        project(self.out, REQUEST, REPO, OWNER,
            {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
            fetch=FakeGitHub())
        with open(self.out, 'rb') as stream:
            self.assertEqual(stream.read(), before)

    def test_merge_preserves_other_entries_and_refuses_different(self):
        with open(self.out, 'w') as stream:
            json.dump({'other-task': {'a1': {'r1': {'event': {},
                'control_repository': REPO, 'trusted_owner': OWNER,
                'destination': {'task_id': 'other-task',
                                'pull_request_number': 3}}}}}, stream)
        os.chmod(self.out, 0o600)
        project(self.out, REQUEST, REPO, OWNER,
            {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
            fetch=FakeGitHub())
        data = self.read()
        self.assertIn('other-task', data)
        self.assertIn(TASK, data)
        with open(self.out, 'w') as stream:
            json.dump({TASK: {ATTEMPT: {REQUEST: {'event': {},
                'control_repository': REPO, 'trusted_owner': OWNER,
                'destination': {'task_id': TASK,
                                'pull_request_number': 99}}}}}, stream)
        os.chmod(self.out, 0o600)
        with self.assertRaisesRegex(ValueError, 'REFUSE_EXISTING_ENTRY_DIFFERENT'):
            project(self.out, REQUEST, REPO, OWNER,
                {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
                fetch=FakeGitHub())

    def test_wrong_origin_reads_fail_closed(self):
        destination = {'task_id': TASK, 'pull_request_number': PR}
        for fake, error in [
                (FakeGitHub(comment_owner='someone-else'),
                 'ENTRY_COMMENT_ORIGIN_MISMATCH'),
                (FakeGitHub(issue_is_pr=False),
                 'DESTINATION_PULL_REQUEST_REQUIRED')]:
            with self.assertRaisesRegex(ValueError, error):
                project(self.out, REQUEST, REPO, OWNER, destination,
                        COMMENT_ID, fetch=fake)
        drifted = FakeGitHub(full_name='Someone-Else/xuanjun-ai-control')
        with self.assertRaisesRegex(ValueError, 'CONTROL_REPOSITORY'):
            project(self.out, REQUEST, REPO, OWNER,
                {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
                fetch=drifted)
        self.assertFalse(os.path.exists(self.out))

    def test_non_code_ready_marker_is_not_projected(self):
        with self.assertRaisesRegex(ValueError, 'PROJECTION_CODE_READY_REQUIRED'):
            project(self.out, REQUEST, REPO, OWNER,
                {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
                fetch=FakeGitHub(marker_payload(event='RECEIVED')))

    def test_expect_binding_mismatch_stops(self):
        with self.assertRaisesRegex(ValueError, 'EXPECTED_BINDING_MISMATCH'):
            project(self.out, REQUEST, REPO, OWNER,
                {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
                fetch=FakeGitHub(), expect={'code_commit': '0' * 40})

    def test_receipt_absent_or_rejected_holds(self):
        destination = {'task_id': TASK, 'pull_request_number': PR}
        with self.assertRaisesRegex(ValueError,
                'HOLD_PRODUCER_RECEIPT_COMMENT_NOT_FOUND'):
            project(self.out, REQUEST, REPO, OWNER, destination, COMMENT_ID,
                fetch=FakeGitHub(receipts=[]))
        rejected = {'status': 'REJECTED_INVALID_ENTRY_ENVELOPE',
                    'source_comment_id': COMMENT_ID, 'authority_effect': 'NONE'}
        holder = FakeGitHub()
        holder.receipts = [{'user': {'login': 'github-actions[bot]'},
            'body': '<!-- XJ_DEV_ENTRY_RECEIPT %s -->'
                    % json.dumps(rejected, sort_keys=True)}]
        with self.assertRaisesRegex(ValueError,
                'HOLD_MAIN_PRODUCER_SCHEMA_OLDER_THAN_SERVICE'):
            project(self.out, REQUEST, REPO, OWNER, destination, COMMENT_ID,
                    fetch=holder)
        self.assertFalse(os.path.exists(self.out))

    def test_receipt_marker_drift_stops(self):
        holder = FakeGitHub()
        drifted = validate_event(holder.event(), REPO, OWNER,
            {'task_id': TASK, 'pull_request_number': PR})
        drifted['code_commit'] = '9' * 40
        holder.receipts = [{'user': {'login': 'github-actions[bot]'},
            'body': '<!-- XJ_DEV_ENTRY_RECEIPT %s -->'
                    % json.dumps(drifted, sort_keys=True)}]
        with self.assertRaisesRegex(ValueError, 'PRODUCER_RECEIPT_MARKER_DRIFT'):
            project(self.out, REQUEST, REPO, OWNER,
                {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
                fetch=holder)

    def test_oversized_projection_refuses_write(self):
        filler = {'fill': 'z' * (MAX_FILE_BYTES - 1000)}
        with open(self.out, 'w') as stream:
            json.dump({'other': {'a': {'r': filler}}}, stream)
        os.chmod(self.out, 0o600)
        with self.assertRaisesRegex(ValueError, 'FILE_TOO_LARGE'):
            project(self.out, REQUEST, REPO, OWNER,
                {'task_id': TASK, 'pull_request_number': PR}, COMMENT_ID,
                fetch=FakeGitHub())
        with open(self.out) as stream:
            self.assertEqual(json.load(stream), {'other': {'a': {'r': filler}}})
        self.assertFalse(os.path.exists(self.out + '.projecting'))


if __name__ == '__main__':
    unittest.main()
