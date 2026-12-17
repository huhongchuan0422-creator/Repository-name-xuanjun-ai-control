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
    replacements={'live-scheme1.js': [('    // Preserve unrelated P23 edits when this independently saved form is removed.', "    const savedPhone=String(person.phone??'').trim();\n    if(/^1[0-9]{10}$/.test(savedPhone))form.elements.account.value=savedPhone;\n    const hint=document.createElement('p');\n    hint.className='metadata';\n    hint.textContent='登录账号默认使用人员资料中的手机号，可修改。初始密码由管理员填写。';\n    form.elements.account.closest('label').after(hint);\n    // Preserve unrelated P23 edits when this independently saved form is removed."), ("     form.elements.password.value='';button.disabled=true;", "     if(account===savedPhone&&peopleDoc.people.some(other=>other.name!==person.name&&String(other.phone??'').trim()===savedPhone)){\n      status.textContent='手机号重复，请核对人员资料或改用其他登录账号。';\n      window.alert(status.textContent);\n      return;\n     }\n     form.elements.password.value='';button.disabled=true;"), ('    if(createAccount&&(!/^[A-Za-z0-9._-]{1,64}$/.test(account)||password.length<8||password.length>128)){', "    if(createAccount&&account===String(person.phone??'').trim()&&previous.people.some(other=>other!==old&&String(other.phone??'').trim()===account)){\n     report('手机号重复，请核对人员资料或改用其他登录账号。');return true;\n    }\n    if(createAccount&&(!/^[A-Za-z0-9._-]{1,64}$/.test(account)||password.length<8||password.length>128)){")]}
    for filename,pairs in replacements.items():
        name='public/'+filename
        original[name]=(root/name).read_bytes()
        assert digest(original[name])=='09b93e9dea9c5dc0e0d2faa41ed5e41bf7d3ef5ca854e8a13acc05d33b531dc9'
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
