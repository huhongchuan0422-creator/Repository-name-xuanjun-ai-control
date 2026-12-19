#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import gzip,hashlib,io,json,os,subprocess,tarfile,tempfile
from pathlib import Path
def sha(b): return hashlib.sha256(b).hexdigest()
def enc(a): return json.dumps(a,sort_keys=True).encode()
b=Path('/var/www/wenwenwenyiyiyi.work')
old=b/'releases/pr122-orbit21-e0ea8925-r2'
assert (b/'current').resolve()==old
pub=Path('/usr/local/libexec/pr122_website_release.py')
assert sha(pub.read_bytes())=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895'
name='pr122-locale21-43a4d9ebbf28-r2'

import zipfile,re
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-43a4d9ebbf28a438c5d5504dda67bc70949851c390088140d355dbb3ad216ed4.zip')
assert p.resolve()==p and sha(p.read_bytes())=='43a4d9ebbf28a438c5d5504dda67bc70949851c390088140d355dbb3ad216ed4'
q=zipfile.ZipFile(p)
meta=json.loads(q.read('delta.json'))
assert meta['baseline']==old.name
targets={r['path']:r for r in meta['files']}
assert len(targets)==len(meta['files']) and len(q.namelist())==len(targets)+1
assert all(re.fullmatch('[a-z0-9./-]+',k) and not k.startswith(('/','global-orbit/','customer/','api/','delivery/','downloads/','en/downloads/')) and '..' not in k for k in targets)
w=Path('/var/lib/xj-cloud-release-intake')/name
w.mkdir(mode=0o700)
bundle=w/'bundle';bundle.mkdir(mode=0o700)
source=w/'source.tar.gz'
seen=set(); rows=[]
def add(rel,data):
    m=tarfile.TarInfo('package/public/'+rel);m.size=len(data);m.mode=420
    tar.addfile(m,io.BytesIO(data))
    rows.append(dict(path=rel,size=len(data),sha256=sha(data),mode=420,uid=0,gid=0))
def replacement(rel):
    new=q.read('public/'+rel)
    assert sha(new)==targets[rel]['sha256']
    seen.add(rel)
    return new
with gzip.GzipFile(filename=source,mode='wb',compresslevel=1,mtime=0) as gz,tarfile.open(fileobj=gz,mode='w') as tar:
    for f in sorted((old/'public').rglob('*')):
        assert f.resolve()==f
        if f.is_dir(): continue
        assert f.is_file()
        rel=f.relative_to(old/'public').as_posix()
        data=f.read_bytes()
        if rel in targets:
            assert targets[rel]['before']==sha(data),rel
            data=replacement(rel)
        add(rel,data)
    for rel in sorted(set(targets)-seen):
        assert targets[rel]['before'] is None and not os.path.lexists(old/'public'/rel)
        add(rel,replacement(rel))
rows.sort(key=lambda row:row['path'])
assert seen==set(targets) and (b/'current').resolve()==old
h=hashlib.sha256()
with source.open('rb') as r:
    for chunk in iter(lambda:r.read(1048576),b''): h.update(chunk)
data={'candidate-manifest.json':enc(dict(schema_version=2,files=rows)),'source-pin.json':enc(dict(schema_version=2,source_archive_sha256=h.hexdigest(),source_archive_size=source.stat().st_size,overlay_baselines={}))}
for k,v in data.items(): (bundle/k).write_bytes(v)
manifest=enc(dict(schema_version=2,files=[dict(path=k,size=len(v),sha256=sha(v)) for k,v in data.items()]))
(bundle/'PACKAGE_MANIFEST.json').write_bytes(manifest)
args=['/usr/bin/python3','-B',str(pub),'prepare','--webroot-base',str(b),'--release-id',name,'--transaction-id',name,'--bundle',str(bundle),'--source-archive',str(source),'--approved-package-manifest-sha256',sha(manifest)]
r=subprocess.run(args,capture_output=True,text=True)
if r.returncode: raise SystemExit((r.stderr or 'PREPARE_FAILED')[-500:])
assert json.loads(r.stdout)['state']=='PREPARED'
PY
