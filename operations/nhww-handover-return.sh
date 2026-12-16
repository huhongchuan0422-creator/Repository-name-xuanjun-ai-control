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
    replacements={'live-scheme1.js':[("      fb(message);window.alert(message);\n      const box=b.closest('.card');\n      if(box&&page.id==='P24'&&!box.querySelector('[data-handover-person-link]')){\n       const link=document.createElement('a');\n       link.dataset.handoverPersonLink='';\n       link.className='button';\n       link.href=E.hash('P23','编辑人员',{person:from.name,personId:from.accountId||'',from:'P20'});\n       link.textContent='返回人员资料';\n       box.append(link);\n      }\n      const current=await get('/nhww/api/nc1');\n      if(current.status===200){version=current.json.version;hydrate(current.json.data);}\n      await loadCases1();projectPeople();E.baseline=E.values();\n", "      window.alert(message);\n      const personPage=E.hash('P23','查看人员',{person:from.name,personId:from.accountId||'',from:'P20'});\n      location.replace(location.pathname+location.search+E.normalize(personPage));\n")]}
    for filename,pairs in replacements.items():
        name='public/'+filename
        original[name]=(root/name).read_bytes()
        assert digest(original[name])=='bdc5df6bf513e35440616798a0b8af82bfae6fbf38102d0294ffd9318aed5bdb'
        data=original[name].decode()
        for before,after in pairs:
            assert data.count(before)==1
            data=data.replace(before,after)
        changes[name]=data.encode()
        subprocess.run(['node','--check'],input=changes[name],check=True)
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
    print('NHWW_HANDOVER_RETURN_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
