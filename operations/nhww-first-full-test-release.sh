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

stage=Path('/var/tmp/nhww-first-full-test-111b4ae6d9ff4d8e')
assert not stage.is_symlink() and stage.stat().st_uid==0 and stage.stat().st_mode & 0o077==0
encoded=b''.join((stage/str(index)).read_bytes() for index in range(3))
assert hashlib.sha256(encoded).hexdigest()=='111b4ae6d9ff4d8e0f0e17c7595aba6c9da1f1d8931a0eedfa98f0a7c7d586df', 'STAGED_PAYLOAD_MISMATCH'
bundle = json.loads(gzip.decompress(base64.b64decode(encoded,validate=True)))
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
