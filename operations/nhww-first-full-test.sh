#!/usr/bin/env bash
set -euo pipefail
python3 - <<'NHWW_INSTALL'
import base64
import fcntl
import gzip
import hashlib
import json
import os
import re
import subprocess
import tempfile
import time
from pathlib import Path

bundle = json.loads(gzip.decompress(base64.b64decode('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')))
active = Path('/opt/nhww/current')
root = active.resolve(strict=True)
backend = 'backend/server.mjs'
original = {}
changes = {}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read(url):
    return subprocess.check_output([
        'curl', '-fsS', '--max-time', '8', '--resolve',
        'xuanjunai.xin:443:127.0.0.1', 'https://xuanjunai.xin/nhww/' + url,
    ])


def write(name, data):
    target = root / name
    info = target.stat()
    fd, path = tempfile.mkstemp(prefix='.nhww-', suffix=target.suffix, dir=target.parent)
    temporary = Path(path)
    try:
        with os.fdopen(fd, 'wb') as handle:
            handle.write(data)
            os.fchown(handle.fileno(), info.st_uid, info.st_gid)
            os.fchmod(handle.fileno(), info.st_mode & 0o777)
            os.fsync(handle.fileno())
        os.replace(temporary, target)
    finally:
        temporary.unlink(missing_ok=True)


def restart():
    subprocess.run(['systemctl', 'restart', 'nhww.service'], check=True, timeout=35)
    for attempt in range(10):
        try:
            read('api/health')
            return
        except subprocess.CalledProcessError:
            if attempt == 9:
                raise
            time.sleep(1)


with open('/run/lock/nhww-first-full-test.lock', 'w') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    for filename, (old_digest, new_digest, hunks) in bundle['frontend'].items():
        name = 'public/' + filename
        original[name] = (root / name).read_bytes()
        assert digest(original[name]) == old_digest, 'FRONTEND_PREIMAGE_CHANGED ' + filename
        source = original[name].decode()
        for start, end, replacement in reversed(hunks):
            source = source[:start] + replacement + source[end:]
        changes[name] = source.encode()
        assert digest(changes[name]) == new_digest, 'FRONTEND_DIGEST_MISMATCH ' + filename
    original[backend] = (root / backend).read_bytes()
    with tempfile.TemporaryDirectory(prefix='nhww-preflight-') as temp:
        temp = Path(temp)
        scope = {}
        exec(bundle['auth'], scope)
        check = temp / 'server.mjs'
        check.write_text(scope['patch_unconfigured_staff'](original[backend].decode()), encoding='utf-8')
        transform = temp / 'dispatch.cjs'
        transform.write_text(bundle['dispatch'], encoding='utf-8')
        subprocess.run(['node', str(transform), str(check)], check=True)
        changes[backend] = check.read_bytes()
        for name, data in changes.items():
            candidate = temp / Path(name).name
            candidate.write_bytes(data)
            subprocess.run(['node', '--check', str(candidate)], check=True)
    tags = {filename: digest(changes['public/'+filename])[:16] for filename in bundle['frontend']}
    for page in sorted((root / 'public').glob('*.html')):
        if page.is_symlink():
            continue
        name = 'public/' + page.name
        data = page.read_bytes()
        updated = data
        for file, tag in tags.items():
            pattern = rb'(src="(?:/nhww/)?'+re.escape(file.encode())+rb')(?:\?[^"]*)?"'
            updated = re.sub(pattern, lambda m: m[1]+b'?v=NHWW-'+tag.encode()+b'"', updated)
        if data != updated:
            original[name], changes[name] = data, updated
    assert {'public/admin.html','public/teacher.html'} <= changes.keys(), 'ENTRY_REFERENCE_MISSING'
    backup = Path(tempfile.mkdtemp(prefix='nhww-first-full-test-', dir='/var/backups'))
    for name, data in original.items():
        target = backup / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    applied = []
    try:
        for name, data in changes.items():
            assert active.resolve(strict=True) == root and (root / name).read_bytes()==original[name], name
            write(name, data)
            applied.append(name)
        restart()
        for filename, tag in tags.items():
            assert read(filename+'?v=NHWW-'+tag) == changes['public/'+filename], filename
        for entry in ['admin.html','teacher.html']:
            assert read(entry+'?first-full-test='+tags['live-scheme1.js']) == changes['public/'+entry], entry
    except BaseException:
        for name in reversed(applied):
            if (root / name).read_bytes() == changes[name]:
                write(name, original[name])
        if backend in applied:
            restart()
        raise
    print('NHWW_FIRST_FULL_TEST_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
