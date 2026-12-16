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

bundle = json.loads(gzip.decompress(base64.b64decode('H4sIAAAAAAACCo1WW4/bVBD+K2kealuk1rEdX5LIrSq6DwgJKsoLWvbh+Hi868Wxg+1kWWUjVVCVqnTpFtSqlZZCYakqpF5ARS290P8C62x44i8w9nGuSlEt7TpnZjyXb74Zu1/14ihMIXSrzUq/CmEab5+Io24KsbyZoGy1SusO00xoWEQ1qOp4TDdNT1N1lekaUbSGXlcZXoRYrgUqEOYqhmY4VLcMw1QarFqrVF3Tcy2FWoaqge5ZTkMxLJ1RomnggqlrJtVN6tXrqmUyDYihWB4BVWlQDEKZ6aCP1VVdVaxaRdctgh63/NCNtuQi4TMx9dJ3YdsWJfvk6qfyOqSiAIJUK38yQdrZEU4L4/NmcZ4cOxAnUVjKOnQdZN8d323bFs4SVTgleFHcFppzYhPFMXSCbaGZpDSFscMY0vkILnRKyZq8GfmhKOwIUmu2hHO0B0UZRQ39j8OK74mzwVRNOH68iJIfhzceZT/ePnz2LLt2U5By80rPh63CQyK7EEAKolvCIkpSK9eeY3EUBMu0mHA3DlvoZoB/LAqTtNKzV+QeDbqQiFILk3nf2QSWyp/AdiL2JDmAcD3dkGaiJljp1GmtNxd0QZkU0o+kwRwIH0CSRvE8DtW1tTVsd+D34ETCNqANypiYJpiqQUyknEkMi7qewiAnolKvIw8NahHLdOquaZI6sZCn1HG1BtOZ13Ad3WRmTkyVWnVPdZWGqxCgDao4hGgOMVTXoqploWvTtExdUVUdVEtzGh6him6ZpmLVdYNAQUyFKCpp1Cr5vZ6Ts4IXQubIrp9QJwB3Z2dF5jTLG30Wx80P1yUOeyWNu9DKK0VfCkEPRu5Kratm6Yo3hLr5Q/ZyDuS9m1gWQNvpdgcir7J0UPBxrxuy1Efen1pmIUrNsBsEc24D6kBgO3IKn6VvF0sjndPnmXUT241Yt406mcWAqa4EkJ9wzJDy3Jwb5pw4naax7+C2waGJAhBqAtctmrKAJsl7tA22EEapz0CY18+khMDc/ynbv3f46rvs/k0Oz1/n744fwKawIEqQaaIg0wKBJB9NR5IdwBkHkbscJ7Ckb3bZsFw9bTGXOvOplEk8vT+TQQlWEG3ZiMCHfhtw3YoF3ZdWs7+bXb6T3bp3+HwXy8oOLhztXfz3xZXRwyfZV6/++XI3O9gdXt07fHbw9/nPhdagpumESDN8skwt5xPuaqPkU0HOGJJukMo85DHbFnm7TjMWdcP0lEqUpoqO+HKpTBNvQ5LgXhrXlh38Onr8cx76rbHLTYRLhjiOYtx4mCbmOHp4PTcZg7q8caVn3EadKE7F8ji7nYprMClNUxSzKK24V5dlOV+UwOkw+v3C8Mat7JsrR7eeZy+vjx7fza4+yZ78xivKE23OWXL58NJedvn7AuRxKv9TxNgEkQ4iRnOeyRsxeIh0FPvrfij1y7mjASypdrZKXS+q1CxttoHFlB+z8zGV+q/Z/q9d/FIeYOKKr5aZVi9PbaJej9JIXJE3aLIh4quJ4NwK0lQ/gCCBRd4kOECujSupE8CZiMn8l+xhJDHGWTiJ/+QwH3Hb5iNXnHA0+an1pslhPQsvdsS8iM4dTgwXy9CwjKMXN0Z/XiuXaq3PPTSnT9e45B23lFHOrHfc4nWP31LtZgHIYBaOaSvrGm+l3lDGrRwgOdjGBK2FIRvu/zL64uXRnQejBwechkfPvx3e3i8XwKVHPNVsbzfbvT784Wn28I9s7+vs4nji3oSqi/NWPjLA1tAg2J6mFgCNx/sq319Sa9l29Ch2f5b/juwnGDPEzwdwpf7MyuSm8zuzeMtM2DngXwCDwX+wi3hzqQoAAA==')))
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


with open('/run/lock/nhww-third-person-save.lock', 'w') as lock:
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
    assert {'public/admin.html','public/teacher.html'} <= changes.keys(), 'ENTRY_REFERENCE_MISSING'
    backup = Path(tempfile.mkdtemp(prefix='nhww-third-person-save-', dir='/var/backups'))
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
        for entry in ['admin.html','teacher.html']:
            assert read(entry+'?third-person-save='+tags['live-scheme1.js']) == changes['public/'+entry], entry
    except BaseException:
        for name in reversed(applied):
            if (root / name).read_bytes() == changes[name]:
                write(name, original[name])
        if backend in applied:
            restart()
        raise
    print('NHWW_THIRD_PERSON_SAVE_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
