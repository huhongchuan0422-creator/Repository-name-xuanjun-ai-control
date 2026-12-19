#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import os,hashlib,json,tarfile
b=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-locale21-43a4d9ebbf28'
prev=b/'releases/pr122-orbit21-e0ea8925-r2'
orig=b/'releases'/name
p=orig/'public'
base=Path('/var/lib/xj-cloud-release-intake')/name
source=base/'source.tar.gz'
def guard():
    assert (b/'current').resolve()==prev and prev.is_dir()
    assert orig.resolve()==orig and p.resolve()==p and orig.stat().st_uid==0
    assert json.loads((b/'transactions'/(name+'.json')).read_bytes())['state']=='ROLLED_BACK'
    assert not any(f.is_symlink() and f.resolve()==orig for f in b.iterdir())
    assert str(orig) not in Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
guard()
def sha(f):
    h=hashlib.sha256()
    for chunk in iter(lambda:f.read(1024*1024),b''):h.update(chunk)
    return h.hexdigest()
pin=json.loads((base/'bundle/source-pin.json').read_bytes())
assert source.resolve()==source and source.is_file() and source.stat().st_uid==0
with source.open('rb') as f:assert sha(f)==pin['source_archive_sha256']
manifest={r['path']:r['sha256'] for r in json.loads((base/'bundle/candidate-manifest.json').read_bytes())['files']}
seen=set()
with tarfile.open(source,'r|gz') as tar:
    for r in tar:
        assert r.isfile() and r.name.startswith('package/public/')
        key=r.name[len('package/public/'):]
        assert key not in seen and key in manifest
        assert sha(tar.extractfile(r))==manifest[key]
        seen.add(key)
assert set(manifest)==seen
keep=[]
for f in p.rglob('*'):
    assert f.resolve()==f and f.stat().st_uid==0
    if f.is_dir():continue
    key=f.relative_to(p).as_posix()
    assert f.is_file() and f.stat().st_nlink==1 and key in manifest
    with f.open('rb') as fd:assert sha(fd)==manifest[key]
    keep.append((f,f.stat()))
assert len(keep)==len(manifest)>0
guard()
dest=base/'archived-public'
assert not dest.exists() and p.stat().st_dev==base.stat().st_dev
os.rename(p,dest)
for f,old in keep:
    q=dest/f.relative_to(p)
    assert q.resolve()==q and os.path.samestat(old,q.stat())
    q.unlink()
PY
