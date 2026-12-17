#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import gzip,hashlib,io,json,os,subprocess,tarfile,tempfile
from pathlib import Path
def sha(b): return hashlib.sha256(b).hexdigest()
def enc(a): return json.dumps(a,sort_keys=True).encode()
b=Path('/var/www/wenwenwenyiyiyi.work')
old=b/'releases/pr122-first-five-be9b5c17-r4'
assert (b/'current').resolve()==old
pub=Path('/usr/local/libexec/pr122_website_release.py')
assert sha(pub.read_bytes())=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895'
name='pr122-geo-robots-d8a28b1a'
w=Path(tempfile.mkdtemp(prefix=name+'-',dir='/var/lib/xj-cloud-release-intake'))
bundle=w/'bundle';bundle.mkdir(mode=0o700)
source=w/'source.tar.gz'
pairs=dict(zip(('zh-cn','en'),[
('5fca65c4b36ec29095aeb5f97344c2408e2ac119d43f3b9f25ac81927ed2a884','d8a28b1a7cd951e8616ab6bc71e88ece1d9e57a120df9996cafedd82a5b60da0'),
('25a51280ea4953217abedd277eb757d11371b4b9e4ae7dd458256ad289013421','6761a37aefbbb7662e3a4185b08ce2a071f361aa5d867abac592feaa56225328')]))
changes={k+'/projects/geo-growth/index.html':v for k,v in pairs.items()}
seen=set(); rows=[]
with gzip.GzipFile(filename=source,mode='wb',compresslevel=1,mtime=0) as gz,tarfile.open(fileobj=gz,mode='w') as tar:
    for f in sorted((old/'public').rglob('*')):
        assert f.resolve()==f
        if f.is_dir(): continue
        assert f.is_file()
        rel=f.relative_to(old/'public').as_posix()
        data=f.read_bytes()
        if rel in changes:
            prev,nxt=changes[rel]
            assert sha(data)==prev
            tag=b'<meta name="robots" content="noindex,nofollow">'
            assert data.count(tag)==1
            data=data.replace(tag,b'',1)
            assert sha(data)==nxt
            seen.add(rel)
        m=tarfile.TarInfo('package/public/'+rel);m.size=len(data);m.mode=420
        tar.addfile(m,io.BytesIO(data))
        rows.append(dict(path=rel,size=len(data),sha256=sha(data),mode=420,uid=0,gid=0))
assert seen==set(changes) and (b/'current').resolve()==old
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
