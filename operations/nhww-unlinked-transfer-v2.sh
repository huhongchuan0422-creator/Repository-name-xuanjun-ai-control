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
    replacements={'public/live-scheme1.js': [('...candidates.map(person=>new Option(person.name,person.name))', "...candidates.map(person=>new Option(person.name+(person.id==null?'（未关联账号）':''),person.key||person.name))"), ('if(candidates.length===1)next.value=candidates[0].name;', 'if(candidates.length===1)next.value=candidates[0].key||candidates[0].name;')], 'backend/server.mjs': [('function orderedCandidates(c,index,people,{useSelection=true}={})', 'function orderedCandidates(c,index,people,{useSelection=true,allowUnlinked=false}={})'), ('  if(person.active===false||!Number.isSafeInteger(person.accountId)||!orderedRoleActions(c,node,person.job).length)return [];\n  const account=accountById.get(person.accountId);', '  if(person.active===false||!orderedRoleActions(c,node,person.job).length)return [];\n  if(person.accountId==null&&allowUnlinked){\n   const key=memberName(person.identityKey||person.name);\n   return names.has(key)?[{id:null,name:person.name,key}]:[];\n  }\n  if(!Number.isSafeInteger(person.accountId))return [];\n  const account=accountById.get(person.accountId);'), ('const nextCandidates=strip(orderedCandidates(c,next,people));', 'const nextCandidates=strip(orderedCandidates(c,next,people,{allowUnlinked:true}));'), ('String(candidate.id)===String(value)||candidate.key===value', '(candidate.id!=null&&String(candidate.id)===String(value))||candidate.key===value')]}
    for name,pairs in replacements.items():
        original[name]=(root/name).read_bytes()
        data=original[name].decode()
        for before,after in pairs:
            assert data.count(before)==1
            data=data.replace(before,after)
        changes[name]=data.encode()
        with tempfile.NamedTemporaryFile(suffix=Path(name).suffix) as candidate:
            candidate.write(changes[name])
            candidate.flush()
            subprocess.run(['node','--check',candidate.name],check=True)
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
    print('NHWW_UNLINKED_TRANSFER_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
