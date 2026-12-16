#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import hashlib, os, re, subprocess, tempfile
from pathlib import Path
from urllib.request import urlopen
root = Path('/opt/nhww/current/public').resolve(strict=True)
script = root / 'live-scheme1.js'
before = script.read_bytes()
source = before.decode('utf-8')
def replace(old,new):
    global source
    assert source.count(old)==1,'Unexpected workbench source: '+old[:70]
    source=source.replace(old,new,1)
replace(" const job=stageJobs[c.stage];\n const flow=", """ if(entry==='teacher'&&c.stage==='待交办'){
  const first=c.flowSnapshot?.nodes?.[0];
  const coordinator=first?.flowExecution==='协调';
  const configured=first?.people?.some(person=>{
   const key=String(person).split('·')[0].trim();
   return (c.handoverPeople?.[key]||key)===signedInName;
  });
  return {done,own:false,claim:c.dispatchAllowed===true&&(!coordinator||configured===true)};
 }
 const job=stageJobs[c.stage];
 const flow=""")
replace(" return {done,own,claim:!node};", " return {done,own,claim:entry!=='teacher'&&!node};")
replace(" if(c.stage==='待交办'&&workMembership(c).claim)return E.hash('P06','',{ncase:c.id,j:'coord'});",""" const membership=workMembership(c);
 if(c.stage==='待交办'&&membership.claim)return E.hash('P06','',{ncase:c.id,j:'coord'});
 if(entry==='teacher'&&!membership.own&&!membership.claim)return E.hash('P05','只读',{ncase:c.id});""")
after = source.encode()
assert b"claim:c.dispatchAllowed===true" in after
tag = hashlib.sha256(after).hexdigest()[:16].encode()
pattern = rb'(src="live-scheme1\.js)(?:\?[^"]*)?"'
edits = {script: (before,after)}
for path in sorted(root.glob('*.html')):
    if path.is_symlink():
        continue
    original = path.read_bytes()
    updated = re.sub(pattern, lambda match: match[1]+b'?v=NHWW-'+tag+b'"', original)
    if updated != original:
        edits[path]=(original,updated)
assert root/'teacher.html' in edits, 'No teacher entry update'
def write(path,data):
    info=path.stat()
    fd,temp=tempfile.mkstemp(dir=root,suffix=path.suffix)
    try:
        with os.fdopen(fd,'wb') as f:
            f.write(data)
            os.fchown(f.fileno(),info.st_uid,info.st_gid)
            os.fchmod(f.fileno(),info.st_mode & 0o777)
        if path==script:
            subprocess.run(['node','--check',temp],check=True)
        os.replace(temp,path)
    finally:
        Path(temp).unlink(missing_ok=True)
backup=Path(tempfile.mkdtemp(prefix='nhww-next-node-ui-',dir='/var/tmp'))
for path,(original,_) in edits.items():
    (backup/path.name).write_bytes(original)
applied=[]
try:
    for path,(_,updated) in edits.items():
        write(path,updated)
        applied.append(path)
    base='https://xuanjunai.xin/nhww/'
    with urlopen(base+'teacher.html?layout='+tag.decode(),timeout=15) as r:
        assert b'live-scheme1.js?v=NHWW-'+tag in r.read()
    with urlopen(base+'live-scheme1.js?v=NHWW-'+tag.decode(),timeout=15) as r:
        assert r.read()==after
except Exception:
    for path in reversed(applied):
        write(path,edits[path][0])
    raise
print('NHWW_TEACHER_PENDING_SCOPE_OK',tag.decode(),len(edits),backup)
PY
