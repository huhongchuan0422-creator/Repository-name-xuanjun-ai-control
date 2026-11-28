"""Project one real GitHub entry comment into the protected native_source file.

Existing-producer reuse only: development_entry_intake.validate_event is the
single consumer contract and GitHub REST reads are the single data source.
This offline tool assembles exactly the fields the installed
task_development_apply native import consumes, verifies them locally, then
merge-writes one task/attempt/request entry atomically. It never signs,
claims, registers, grants authority, executes code, invents fixtures, or
overwrites an existing different trusted entry; it fails closed and says why.

Trust semantics (no invented fields):
- repository.full_name, issue number/pull_request marker, comment
  id/body/user are direct REST reads of the real objects.
- action='created' and sender.login restate the real comment creation. The
  projection additionally requires the workflow's own receipt comment
  (XJ_DEV_ENTRY_RECEIPT quoting the same source_comment_id) as external proof
  that GitHub processed that created event through the existing producer.
  A REJECTED receipt against a locally VALID marker means the main-side
  producer schema drifted from the installed service schema (the original
  non-projection root cause); the tool holds and reports it instead of
  bypassing either side.
"""
import argparse
import hashlib
import json
import os
import re
import stat
import sys
import urllib.request

from development_entry_intake import validate_event

RECEIPT_MARKER = re.compile(r'<!-- XJ_DEV_ENTRY_RECEIPT (\{[^\n]*\}) -->')
MAX_FILE_BYTES = 65536  # secure_file_input bound enforced by the service reader
MAX_PAGES = 10
RECEIPT_BINDINGS = ('task_id', 'attempt_id', 'lease_id', 'fence', 'epoch',
                    'code_commit', 'target_base_sha', 'spec_sha256',
                    'checkpoint_sha256')


def _unique(pairs):
    value = {}
    for key, item in pairs:
        if key in value:
            raise ValueError('DUPLICATE_API_JSON_KEY')
        value[key] = item
    return value


def github_json_any(url, token):
    """Bounded strict-JSON REST read; dict-only objects use github_dict."""
    request = urllib.request.Request(url, headers={
        'Authorization': 'Bearer ' + token,
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'xuanjun-native-source-project'})
    with urllib.request.urlopen(request, timeout=15) as response:
        raw = response.read(2097153)
    if len(raw) > 2097152:
        raise ValueError('BOUNDED_GITHUB_RESPONSE_REQUIRED')
    value = json.loads(raw.decode('utf-8'), object_pairs_hook=_unique,
        parse_constant=lambda _: (_ for _ in ()).throw(ValueError('NONFINITE_API_JSON')))
    if not isinstance(value, (dict, list)):
        raise ValueError('API_OBJECT_OR_LIST_REQUIRED')
    return value


def github_dict(url, token):
    value = github_json_any(url, token)
    if not isinstance(value, dict):
        raise ValueError('API_OBJECT_REQUIRED')
    return value


def build_event(fetch, control_repository, pull_request_number, comment_id,
                trusted_owner):
    """Return the exact minimal issue_comment envelope the consumer reads."""
    prefix = 'https://api.github.com/repos/' + control_repository
    issue_suffix = '/issues/' + str(pull_request_number)
    repo = fetch(prefix)
    if not isinstance(repo, dict) or repo.get('full_name') != control_repository:
        raise ValueError('CONTROL_REPOSITORY_READBACK_MISMATCH')
    issue = fetch(prefix + issue_suffix)
    if (not isinstance(issue, dict) or issue.get('number') != pull_request_number
            or 'pull_request' not in issue):
        raise ValueError('DESTINATION_PULL_REQUEST_REQUIRED')
    comment = fetch(prefix + '/issues/comments/' + str(comment_id))
    if (not isinstance(comment, dict) or not isinstance(comment.get('id'), int)
            or comment['id'] < 1
            or comment.get('issue_url') != prefix + issue_suffix
            or comment.get('user', {}).get('login') != trusted_owner):
        raise ValueError('ENTRY_COMMENT_ORIGIN_MISMATCH')
    login = comment['user']['login']
    return {
        'action': 'created',
        'repository': {'full_name': repo['full_name']},
        'sender': {'login': login},
        'issue': {'number': issue['number'], 'pull_request': issue['pull_request']},
        'comment': {'id': comment['id'], 'body': comment['body'],
                    'user': {'login': login}},
    }


def find_producer_receipt(fetch, control_repository, pull_request_number,
                          comment_id):
    """Read the real workflow receipt quoting this comment; never synthesize."""
    prefix = ('https://api.github.com/repos/' + control_repository
              + '/issues/' + str(pull_request_number) + '/comments')
    for page in range(1, MAX_PAGES + 1):
        batch = fetch(prefix + '?per_page=100&page=' + str(page))
        if not isinstance(batch, list):
            raise ValueError('COMMENT_PAGE_REQUIRED')
        for item in batch:
            if not isinstance(item, dict):
                continue
            for raw in RECEIPT_MARKER.findall(item.get('body', '') or ''):
                value = json.loads(raw, object_pairs_hook=_unique)
                if value.get('source_comment_id') == comment_id:
                    return value
        if len(batch) < 100:
            return None
    return None


def _read_existing(out_path):
    from secure_file_input import read_owned_secret_file
    try:
        current = read_owned_secret_file(out_path, 'TRUSTED_NATIVE_SOURCE')
    except FileNotFoundError:
        return {}
    except ValueError as failure:
        message = str(failure)
        if 'NOT_FOUND' in message or 'No such file' in message:
            return {}
        raise
    return json.loads(current, object_pairs_hook=_unique)


def _write_atomic(out_path, payload):
    directory = os.path.dirname(os.path.abspath(out_path))
    if not os.path.isdir(directory):
        raise ValueError('NATIVE_SOURCE_DIRECTORY_REQUIRED')
    raw = payload.encode('utf-8')
    if len(raw) > MAX_FILE_BYTES:
        raise ValueError('TRUSTED_NATIVE_SOURCE_FILE_TOO_LARGE')
    tmp = out_path + '.projecting'
    descriptor = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(descriptor, 'wb') as stream:
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        info = os.lstat(tmp)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise ValueError('NATIVE_SOURCE_TEMP_SHAPE')
        os.replace(tmp, out_path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def project(out_path, request_id, control_repository, trusted_owner,
            destination, comment_id, token=None, fetch=None, expect=None):
    """Merge-write one verified real event entry; idempotent on identical bytes."""
    if fetch is None:
        if not token:
            raise ValueError('OPERATOR_TOKEN_REQUIRED_FOR_REAL_READS')
        def fetch(url, _token=None):
            return github_json_any(url, token)
    entry_event = build_event(fetch, control_repository,
        destination['pull_request_number'], comment_id, trusted_owner)
    receipt = validate_event(entry_event, control_repository, trusted_owner,
                             destination)
    if receipt.get('event') != 'CODE_READY':
        raise ValueError('PROJECTION_CODE_READY_REQUIRED')
    if expect is not None and any(receipt.get(k) != v for k, v in expect.items()):
        raise ValueError('PROJECTION_EXPECTED_BINDING_MISMATCH')
    producer = find_producer_receipt(fetch, control_repository,
        destination['pull_request_number'], comment_id)
    if producer is None:
        raise ValueError('HOLD_PRODUCER_RECEIPT_COMMENT_NOT_FOUND')
    status = producer.get('status')
    if status == 'RECEIPT_VALIDATED_NOT_ADMITTED':
        if any(producer.get(k) != receipt.get(k) for k in RECEIPT_BINDINGS
               if k in producer):
            raise ValueError('PRODUCER_RECEIPT_MARKER_DRIFT')
    elif status == 'REJECTED_INVALID_ENTRY_ENVELOPE':
        raise ValueError('HOLD_MAIN_PRODUCER_SCHEMA_OLDER_THAN_SERVICE')
    else:
        raise ValueError('UNEXPECTED_PRODUCER_RECEIPT_STATUS')
    entry = {'event': entry_event, 'control_repository': control_repository,
             'trusted_owner': trusted_owner, 'destination': dict(destination)}
    serialized = json.dumps(entry, sort_keys=True, separators=(',', ':'))

    data = _read_existing(out_path)
    if not isinstance(data, dict):
        raise ValueError('TRUSTED_NATIVE_SOURCE_ROOT_REQUIRED')
    task_id = destination['task_id']
    attempt_id = receipt['attempt_id']
    task = data.get(task_id, {})
    if not isinstance(task, dict):
        raise ValueError('TRUSTED_NATIVE_SOURCE_TASK_SHAPE')
    attempt = task.get(attempt_id, {})
    if not isinstance(attempt, dict):
        raise ValueError('TRUSTED_NATIVE_SOURCE_ATTEMPT_SHAPE')
    existing = attempt.get(request_id)
    if existing is not None:
        if json.dumps(existing, sort_keys=True,
                      separators=(',', ':')) == serialized:
            return {'state': 'UNCHANGED', 'task_id': task_id,
                    'attempt_id': attempt_id, 'request_id': request_id,
                    'entry_sha256': hashlib.sha256(serialized.encode()).hexdigest(),
                    'code_commit': receipt['code_commit'],
                    'source_comment_id': receipt['source_comment_id'],
                    'producer_receipt_status': status}
        raise ValueError('REFUSE_EXISTING_ENTRY_DIFFERENT')
    attempt[request_id] = json.loads(serialized)
    task[attempt_id] = attempt
    data[task_id] = task
    payload = json.dumps(data, sort_keys=True, separators=(',', ':'))
    _write_atomic(out_path, payload)
    return {'state': 'PROJECTED', 'task_id': task_id,
            'attempt_id': attempt_id, 'request_id': request_id,
            'entry_sha256': hashlib.sha256(serialized.encode()).hexdigest(),
            'file_sha256': hashlib.sha256(payload.encode()).hexdigest(),
            'file_bytes': len(payload.encode()),
            'code_commit': receipt['code_commit'],
            'target_base_sha': receipt['target_base_sha'],
            'spec_sha256': receipt['spec_sha256'],
            'checkpoint_sha256': receipt['checkpoint_sha256'],
            'source_comment_id': receipt['source_comment_id'],
            'producer_receipt_status': status}


def main(argv=None):
    parser = argparse.ArgumentParser(
        description='Project the real CODE_READY entry comment into the host '
                    'native_source file through the existing intake contract.')
    parser.add_argument('--out-file', required=True)
    parser.add_argument('--request-id', required=True)
    parser.add_argument('--control-repository', required=True)
    parser.add_argument('--trusted-owner', required=True)
    parser.add_argument('--task-id', required=True)
    parser.add_argument('--attempt-id', required=True)
    parser.add_argument('--pull-request', required=True, type=int)
    parser.add_argument('--comment-id', required=True, type=int)
    parser.add_argument('--expect-code-commit', default=None)
    args = parser.parse_args(argv)
    destination = {'task_id': args.task_id, 'pull_request_number': args.pull_request}
    expect = ({'code_commit': args.expect_code_commit}
              if args.expect_code_commit else None)
    summary = project(args.out_file, args.request_id, args.control_repository,
        args.trusted_owner, destination, args.comment_id,
        token=os.environ.get('GITHUB_TOKEN'), expect=expect)
    print(json.dumps(summary, sort_keys=True))
    return 0


if __name__ == '__main__':
    sys.exit(main())
