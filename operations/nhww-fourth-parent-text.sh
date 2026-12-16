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

bundle = json.loads(gzip.decompress(base64.b64decode('H4sIAAAAAAACCl1UTW/bRhD9KwQvS8ISw6XMJemIMnJrLr36IOkwXC4tBhQpcFeCDcdA0VZxkqLoIUWKAEWaFAiaok1yCPLVIu6PaSnL/6JD0k5s34azb2bevjfLAz0pi1yJPNa3tAMdZjPrlsRwqFPwhet7TsIYi7nXi1lC7cChnAc96kMUCBrZDAB8x+VCbDLH9wMWINqPNoE6ekfTXcoZdWPmeAHnmwI8m9ksiWhEaeRx6tseswOeuIwK29t0bcpiP3YjsGNs4fkB9hgOHb9HO1qPBgw78iKXShNxqooyNDKIRNZZQDYXISGdBKZpth8mkElhhoODTChtLyT9OF1oPAMpw5Helo50LQYF3farjdN8NlfdaRELhE0hn0M20gf9ZsagL2eQX2nSbY4QQzaaaIP0r9WwQf9aW0Q2jJbSNiFbl2nUY2RTGqncIKt731X3n6+PH1TLZ6RD2ukYSJEJrkRMzBa3fvXi9JfX649/rh4eVS9+QsSiSLk4P75xc328rO7/jnlIMYmEcOigiZTYU1AK0KBMoaWOPD5RR0VmGXAxKbJYlHiyfvWuevpHdefRBQjSFZIbjeBN9/OmA3J9lOtjtKvnBg66Ffi1W2lyJoBZCjUvc23vEyXE1/ZIFUoFSsghyj++jgVSmXsbV0xrrWmAtSVS4c7uIhmphva4kf08YwwJqoOsT3/9dv3bXRTixs2zcGylOc/mqLuB/cztC5Kcz5Hz3V0hVVrkKMclnarj5enR0clfr1vhL0tx+zYa82715MPq+5fVy8enj5arb5bVnTfrp8+q5XL15D0mT/5+sHr8879ffU2uCLdFmszl62ZpLrrAaybtlkhlyQydNqhpTWFmqHBQO646mMdGSu6kamKQ/z7+c/Ljc4KXA87FTJEtFYYhqX54uHp7l2wTDjkXWbvqOHmewwJSvGOGK2Rat4oUl+jz3ny2qrHWYb7rdzSHBc6ZuUOiBPCJKOuFi6dpflHkuODzqciVFRXxvlU/MSmUhYly3zQPRrmWTmdFqQxi4asRgk/OXiP+gLYX4Zdf7Ox0mRsEXpQkEDD8ufg+MS0Oik8Mo37ehyYyO6zJjceHh/8DD99Cl8oEAAA=')))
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


with open('/run/lock/nhww-fourth-parent-text.lock', 'w') as lock:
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
    with tempfile.TemporaryDirectory(prefix='nhww-preflight-') as temp:
        for name, data in changes.items():
            candidate = Path(temp) / Path(name).name
            candidate.write_bytes(data)
            subprocess.run(['node','--check',str(candidate)],check=True)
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
    assert {'public/index.html','public/parent.html'} <= changes.keys(), 'ENTRY_REFERENCE_MISSING'
    backup = Path(tempfile.mkdtemp(prefix='nhww-fourth-parent-text-', dir='/var/backups'))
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
        read('api/health')
        for filename, tag in tags.items():
            assert read(filename+'?v=NHWW-'+tag) == changes['public/'+filename], filename
        for entry in ['index.html','parent.html']:
            assert read(entry+'?fourth-parent-text='+tags['app.js']) == changes['public/'+entry], entry
    except BaseException:
        for name in reversed(applied):
            if (root / name).read_bytes() == changes[name]:
                write(name, original[name])
        if backend in applied:
            restart()
        raise
    print('NHWW_FOURTH_PARENT_TEXT_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
