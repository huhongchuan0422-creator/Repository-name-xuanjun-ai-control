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

stage=Path('/var/tmp/nhww-fifth-workflow-27e0afdc3b7cf9ea')
assert not stage.is_symlink() and stage.stat().st_uid==0 and stage.stat().st_mode & 0o077==0
packed=b''.join((stage/str(index)).read_bytes() for index in range(3))
assert hashlib.sha256(packed).hexdigest()=='27e0afdc3b7cf9ea91af4366589ea6b9678b641c95e872de62b5f0dfc66daf1e', 'STAGED_PAYLOAD_MISMATCH'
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


with open('/run/lock/nhww-fifth-workflow.lock', 'w') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    replacements={'live-scheme1.js': [('if(item)goto(caseHref(item));', "if(item){\n  location.replace(location.pathname+'?api=1'+E.normalize(caseHref(item)));\n  return;\n }\n window.alert('该事项已流转，请查看当前待办。');"), ('if(jobElement&&jobElement.textContent!==jobTitle)jobElement.textContent=jobTitle;', 'if(jobElement){\n  const label=jobElement.firstChild;\n  if(label?.nodeType===3)label.nodeValue=jobTitle;\n  else jobElement.prepend(document.createTextNode(jobTitle));\n }')], 'app.js': [('const caseNo=()=>(', "const caseNo=()=>liveStaffTemplate?'':("), ("'<p>'+D.original+'</p><div", "'<p>'+(liveStaffTemplate?'':D.original)+'</p><div")]}
    scope = {'staged_sources':changes}
    if bundle['module']:
        exec(bundle['module'],scope)
    with tempfile.TemporaryDirectory(prefix='nhww-preflight-') as temporary:
        temporary=Path(temporary)
        for name,(kind,transform) in bundle['transforms'].items():
            original[name]=(root/name).read_bytes()
            candidate=temporary/Path(name).name
            if kind=='py':
                data=original[name].decode()
                if name=='backend/case-notices.mjs':
                    data=data.replace('[...selected.values()].sort((left,right)=>(right.created||0)-(left.created||0)).slice(0,100)','[...selected.values()]')
                data=scope[transform](data)
                if name=='backend/case-notices.mjs':
                    data=data.replace('const items=[...selected.values()];','const items=[...selected.values()].sort((left,right)=>(right.created||0)-(left.created||0));')
                for before,after in replacements.get(Path(name).name,[]):
                    assert data.count(before)==1
                    data=data.replace(before,after)
                candidate.write_bytes(data.encode())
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
    print('NHWW_SECOND_FULL_TEST_OK', json.dumps(tags), str(backup))

NHWW_INSTALL
