#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import gzip,hashlib,io,json,os,subprocess,tarfile,tempfile
from pathlib import Path
def sha(b): return hashlib.sha256(b).hexdigest()
def enc(a): return json.dumps(a,sort_keys=True).encode()
b=Path('/var/www/wenwenwenyiyiyi.work')
old=b/'releases/pr122-geo-robots-d8a28b1a'
assert (b/'current').resolve()==old
pub=Path('/usr/local/libexec/pr122_website_release.py')
assert sha(pub.read_bytes())=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895'
name='pr122-orbit21-e0ea8925-r2'
w=Path(tempfile.mkdtemp(prefix=name+'-',dir='/var/lib/xj-cloud-release-intake'))
bundle=w/'bundle';bundle.mkdir(mode=0o700)
source=w/'source.tar.gz'

z=Path('/var/lib/xj-cloud-release-intake/verified/e79963191bfa9eaa76a8414298bcbe04f5218c490af1670e65246322bedb01fd.zip')
assert sha(z.read_bytes())=='e79963191bfa9eaa76a8414298bcbe04f5218c490af1670e65246322bedb01fd'
assert not (old/'public/global-orbit').exists()
import re,zipfile
with zipfile.ZipFile(z) as f:
    src=f.read('orbit21.html')
assert sha(src)=='ef0c82463de635e2b39fcbb3583859baad3287933e92ca8c360ff39f4638e4e3'
s=src.decode().replace('snapshot.coverageVerified!==false','snapshot.coverageVerified===true')
css,=re.findall(r'<style>(.*?)</style>',s,re.S)
s=s.replace('<style>'+css+'</style>','<link rel="stylesheet" href="/global-orbit/orbit-e799.css">')
css+='\nimg.orbit-brand{'+re.search(r' style="([^"]+)"',s)[1]+'}\n'
s=re.sub(r' style="[^"]+"',' class="orbit-brand"',s,count=1)
s=re.sub(r' (onclick|style)="[^"]+"','',s)
for i,col in enumerate(['#66e5ff','#739aff','#66e4f7','#62eec3','#b4a1ff']):
    css+='.kpis .kpi:nth-child(%d){--c:%s}\n'%(i+1,col)
js,=re.findall(r'<script>(.*?)</script>',s,re.S)
s=s.replace('<script>'+js+'</script>','<script src="/global-orbit/orbit-e799.js"></script>')
js+="""
document.addEventListener('click',e=>{
 const b=e.target.closest('button');if(!b)return;
 const i=Array.from(b.parentElement.children).indexOf(b);
 if(b.matches('nav button'))detail(copy().navigation[i],i===4);
 else if(b.matches('.kpi'))detail(copy()[labels[i]]);
 else if(b.matches('dialog .mini'))b.closest('dialog').close();
 else if(b.matches('.play'))toggle();
 else if(b.matches('.globeTag'))jobs();
 else if(b.matches('.event'))eventInfo();
 else if(b.dataset.globeLabel)({zoomIn:()=>zoomBy(.1),zoomOut:()=>zoomBy(-.1),reset:resetView})[b.dataset.globeLabel]();
});
"""
changes={'global-orbit/'+n:t.encode() for n,t in [('index.html',s),('orbit-e799.css',css),('orbit-e799.js',js)]}
changes["global-orbit/index.html"]=changes["global-orbit/index.html"].replace(b"'unsafe-inline'",b"'self'")

assert {k.split('/')[-1]:sha(v) for k,v in changes.items()}=={'index.html': 'e0ea8925011124b9992a92363a4d46a0e0cf34180fdf19adcb9eaa258918202e', 'orbit-e799.css': '72767defef536d2872b3fd879f12dfb38295d2eeaa4fe7ecdd276f1be1726803', 'orbit-e799.js': '96628db35829a5ab70febe2746cada22ed1a702ed754359f4a79a9a9ceaeaf7f'}
seen=set(); rows=[]
with gzip.GzipFile(filename=source,mode='wb',compresslevel=1,mtime=0) as gz,tarfile.open(fileobj=gz,mode='w') as tar:
    for f in sorted((old/'public').rglob('*')):
        assert f.resolve()==f
        if f.is_dir(): continue
        assert f.is_file()
        rel=f.relative_to(old/'public').as_posix()
        data=f.read_bytes()
        m=tarfile.TarInfo('package/public/'+rel);m.size=len(data);m.mode=420
        tar.addfile(m,io.BytesIO(data))
        rows.append(dict(path=rel,size=len(data),sha256=sha(data),mode=420,uid=0,gid=0))
    for rel,data in sorted(changes.items()):
        m=tarfile.TarInfo('package/public/'+rel);m.size=len(data);m.mode=420
        tar.addfile(m,io.BytesIO(data))
        rows.append(dict(path=rel,size=len(data),sha256=sha(data),mode=420,uid=0,gid=0))
        seen.add(rel)
rows.sort(key=lambda r:r['path'])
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
