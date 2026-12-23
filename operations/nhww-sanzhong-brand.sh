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


with open('/run/lock/nhww-fifth-workflow.lock', 'w') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    old_brand='您呼我为'
    new_brand='三中回响'
    old_line='倾听每一份声音，回应每一份期待'
    new_line='温情倾听每一种声音，暖心回应每一种期待'
    hero_found=False
    for asset in sorted((root/'public').iterdir()):
        if asset.is_symlink() or not asset.is_file() or asset.suffix not in ('.html','.js','.css','.json','.webmanifest','.svg','.mjs'):
            continue
        data=asset.read_bytes()
        if old_brand.encode() not in data and old_line.encode() not in data:
            continue
        name='public/'+asset.name
        original[name]=data
        source=data.decode('utf-8')
        hero_found=hero_found or old_line in source
        changes[name]=source.replace(old_brand,new_brand).replace(old_line,new_line).replace('倾听每一份声音<br>回应每一份期待','温情倾听每一种声音<br>暖心回应每一种期待').encode()
        if asset.suffix in ('.js','.mjs'):
            with tempfile.NamedTemporaryFile(suffix=asset.suffix) as candidate:
                candidate.write(changes[name])
                candidate.flush()
                subprocess.run(['node','--check',candidate.name],check=True)
    assert hero_found,'HERO_COPY_MISSING'
    tags={Path(name).name:digest(data)[:16] for name,data in changes.items() if Path(name).suffix in ('.js','.mjs','.css')}
    for page in sorted((root / 'public').glob('*.html')):
        if page.is_symlink():
            continue
        name = 'public/' + page.name
        data = page.read_bytes()
        updated = data
        for file, tag in tags.items():
            pattern = rb'((?:src|href)="(?:/nhww/)?'+re.escape(file.encode())+rb')(?:\?[^"]*)?"'
            updated = re.sub(pattern, lambda m: m[1]+b'?v=NHWW-'+tag.encode()+b'"', updated)
        updated=updated.replace(old_brand.encode(),new_brand.encode()).replace(old_line.encode(),new_line.encode())
        if data != updated:
            original[name], changes[name] = data, updated
    assert {'public/admin.html'} <= changes.keys(), 'ENTRY_REFERENCE_MISSING'
    backup = Path(tempfile.mkdtemp(prefix='nhww-fifth-workflow-', dir='/var/backups'))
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
        for entry in ['index.html','parent.html','teacher.html','admin.html']:
            assert read(entry+'?brand-refresh=1') == changes['public/'+entry], entry
    except BaseException:
        for name in reversed(applied):
            if (root / name).read_bytes() == changes[name]:
                write(name, original[name])
        if any(n.startswith('backend/') for n in applied):
            restart()
        raise
    print('NHWW_BRAND_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
