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

stage=Path('/var/tmp/nhww-third-node-actions-617ed712b9917a31')
assert not stage.is_symlink() and stage.stat().st_uid==0 and stage.stat().st_mode & 0o077==0
packed=b''.join((stage/str(index)).read_bytes() for index in range(4))
assert hashlib.sha256(packed).hexdigest()=='617ed712b9917a31389c5e85a0fe17c3854ca1e706ca565dfb9246cfd2ce3a71', 'STAGED_PAYLOAD_MISMATCH'
bundle=json.loads(gzip.decompress(base64.b64decode(packed,validate=True)))
active = Path('/opt/nhww/current')
root = active.resolve(strict=True)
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


with open('/run/lock/nhww-third-node-actions.lock', 'w') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    scope = {'staged_sources':changes}
    if bundle['module']:
        exec(bundle['module'],scope)
    with tempfile.TemporaryDirectory(prefix='nhww-preflight-') as temporary:
        temporary=Path(temporary)
        for name,(kind,transform) in bundle['transforms'].items():
            original[name]=(root/name).read_bytes()
            candidate=temporary/Path(name).name
            if kind=='py':
                candidate.write_bytes(scope[transform](original[name].decode()).encode())
            else:
                candidate.write_bytes(original[name])
                helper=temporary/'transform.cjs'
                helper.write_text(bundle['helpers'][transform],encoding='utf-8')
                subprocess.run(['node',str(helper),str(candidate)],check=True)
                if kind=='js+py':
                    candidate.write_bytes(scope['patch_parent_progress'](candidate.read_text(encoding='utf-8')).encode())
            subprocess.run(['node','--check',str(candidate)],check=True)
            changes[name]=candidate.read_bytes()
    tags={Path(name).name:digest(data)[:16] for name,data in changes.items() if name.startswith('public/')}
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
    backup = Path(tempfile.mkdtemp(prefix='nhww-third-node-actions-', dir='/var/backups'))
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
            assert read(entry+'?second-full-test='+tags['live-scheme1.js']) == changes['public/'+entry], entry
    except BaseException:
        for name in reversed(applied):
            if (root / name).read_bytes() == changes[name]:
                write(name, original[name])
        if any(n.startswith('backend/') for n in applied):
            restart()
        raise
    print('NHWW_SECOND_FULL_TEST_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
