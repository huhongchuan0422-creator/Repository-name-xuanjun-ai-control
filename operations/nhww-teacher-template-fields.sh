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
    volume=os.statvfs(root)
    if volume.f_bavail*volume.f_frsize<64*1024*1024:
        raise SystemExit(141)
    scope = {}
    exec('"""Support approved WeChat enum fields and original submission time."""\ndef patch_notice_fields(source):\n    before = "Object.entries(cfg.fields).every(([key,field])=>/^\\\\w{1,40}$/.test(key)&&[\'caseId\',\'category\',\'stage\',\'time\',\'submittedAt\'].includes(field)))configs[kind]=cfg;"\n    after = r"""Object.entries(cfg.fields).every(([key,field])=>/^\\w{1,40}$/.test(key)&&[\'caseId\',\'category\',\'stage\',\'time\',\'submittedAt\'].includes(field))&&\n    Object.entries(cfg.constants??{}).every(([key,value])=>/^const\\d+$/.test(key)&&typeof value===\'string\'&&value.trim()===value&&\n      value.length>0&&value.length<=40&&!Object.hasOwn(cfg.fields,key)))configs[kind]=cfg;"""\n    # The JavaScript source contains one literal backslash per regexp escape.\n    before = before.replace(\'\\\\\\\\w\',\'\\\\w\')\n    changes = [\n        (before,after),\n        ("     if(Number.isFinite(recipient.submittedAt))fields.submittedAt=calendar.format(recipient.submittedAt);",\n         """     const submittedAt=recipient.submittedAt??(Object.values(cfg.fields).includes(\'submittedAt\')?publishedCase(row)?.createdAt:undefined);\n     if(Number.isFinite(submittedAt))fields.submittedAt=calendar.format(submittedAt);"""),\n        ("data:Object.fromEntries(Object.entries(cfg.fields).map(([key,field])=>[key,{value:fields[field]}]))",\n         "data:Object.fromEntries([...Object.entries(cfg.fields).map(([key,field])=>[key,{value:fields[field]}]),...Object.entries(cfg.constants??{}).map(([key,value])=>[key,{value}])])"),\n    ]\n    for old,new in changes:\n        assert source.count(old)==1,old\n        source=source.replace(old,new)\n    return source\n',scope)
    for name,transform in [('backend/case-notices.mjs','patch_notice_fields')]:
        original[name]=(root/name).read_bytes()
        changes[name]=scope[transform](original[name].decode()).encode()
        with tempfile.NamedTemporaryFile(suffix='.mjs') as candidate:
            candidate.write(changes[name])
            candidate.flush()
            subprocess.run(['node','--check',candidate.name],check=True)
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
        for name,data in changes.items():
            assert (root/name).read_bytes()==data, name
    except BaseException:
        for name in reversed(applied):
            if (root / name).read_bytes() == changes[name]:
                write(name, original[name])
        if any(n.startswith('backend/') for n in applied):
            restart()
        raise
    print('NHWW_TEACHER_FIELDS_OK',str(backup))

NHWW_INSTALL
