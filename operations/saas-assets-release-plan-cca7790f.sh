#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,json,os,subprocess,tempfile,zipfile
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/saas-assets-cca7790f')
vhost=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
names=('asset_library_center.py','asset_library_store.py')
drop=Path('/etc/systemd/system/xuanjun-customer-center.service.d/77-saas-asset-library.conf')
assert not drop.exists() and not drop.is_symlink()
rootmanifest=app/'CUSTOMER_MANIFEST.json'
def sha(raw):return hashlib.sha256(raw).hexdigest()
def read(file):
    assert file.resolve()==file and file.is_file()
    return file.read_bytes()
def edit(data,old,new):
    assert data.count(old)==1
    out=data.replace(old,new,1)
    assert out.count(new)==1 and out.replace(new,old,1)==data
    return out
def parse(file):return json.loads(read(file))
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
zip_path=Path('/srv/xj-shanghai-publish/registered-incoming/ops-cca7790f174610a49ade8523efac4ed94f2e9de1e1ffc9fb5a4ba148a688fbee.zip')
assert sha(read(zip_path))=='cca7790f174610a49ade8523efac4ed94f2e9de1e1ffc9fb5a4ba148a688fbee'
with zipfile.ZipFile(zip_path) as archive:
    zip_manifest=json.loads(archive.read('manifest.json'))
    def get(name):
        raw=archive.read(name)
        assert sha(raw)==zip_manifest[name]
        return raw
    scripts={'scripts/'+name:get(name) for name in names}
    fragment=get('asset-library-workspace.js').rstrip()+b'\n'
manifest=parse(rootmanifest)
rows={item['path']:item for item in manifest['files']}
assert len(rows)==len(manifest['files']) and all(name not in rows and not (app/name).exists() and not (app/name).is_symlink() for name in scripts)
before={}
after={}
keys=('scripts/saas_bundle_access.py','scripts/office_listener.py','scripts/pr122_customer_http.py','deploy/pr122-customer-center/ui/app.js')
for name in keys:
    path=app/name
    raw=read(path)
    assert rows[name]['sha256']==sha(raw) and rows[name]['size']==len(raw)
    before[str(path)]=raw
    after[str(path)]=raw
for name,old,new in [
    (keys[0],b'\nSKU = ',"\nTITLES['asset-library'] = '创作素材库'\nSKU = ".encode('utf8')),
    (keys[1],b"from scripts.office_center import PREFIX,ROUTES",b"from scripts.office_center import PREFIX,ROUTES\nfrom scripts.asset_library_center import PREFIX as ASSET_PREFIX, OPS as ASSET_OPS"),
    (keys[1],b"'/customer/center/api/voice-orders/submit'}",b"'/customer/center/api/voice-orders/submit'}|{ASSET_PREFIX+op for op in ASSET_OPS}"),
    (keys[2],b"                    if path in ('/customer/center/api/voice-orders/draft','/customer/center/api/voice-orders/submit'):",b"""                    if path.startswith(PREFIX+'api/asset-library/'):
                        if not getattr(self,'office_only',False):return self.reply(404,{})
                        self.close_connection=True
                        app.source_identity(self.connection,self.headers)
                        if app.deployment_profile not in (GEO_TRIAL,FULL):raise Denied('WORKSPACE_CHANGE')
                        _account_browser(self.headers)
                        from scripts import asset_library_center
                        center=app.factory()
                        status,answer=asset_library_center.dispatch(self,app,center)
                        return asset_library_center.reply(self,status,answer)
                    if path in ('/customer/center/api/voice-orders/draft','/customer/center/api/voice-orders/submit'):"""),
    (keys[2],b"'document-dates','voice-orders'):",b"'document-dates','voice-orders','asset-library'):"),
    (keys[3],b"    if (keys.has('video-studio')) launch(",fragment+b"    if (keys.has('video-studio')) launch("),
    (keys[3],b"document-dates|voice-orders)$",b"document-dates|voice-orders|asset-library)$"),
    (keys[3],"'voice-orders':'语音录单'}".encode(),"'voice-orders':'语音录单','asset-library':'创作素材库'}".encode())
]:
    p=str(app/name)
    after[p]=edit(after[p],old,new)
for name in keys:
    raw=after[str(app/name)]
    rows[name].update(sha256=sha(raw),size=len(raw))
for name in (*keys,*scripts):
    if name.endswith('.py'):
        compile(scripts[name] if name in scripts else after[str(app/name)],name,'exec')
with tempfile.NamedTemporaryFile(suffix='.js') as f:
    f.write(after[str(app/keys[3])]);f.flush()
    subprocess.run(['node','--check',f.name],check=True,capture_output=True,timeout=10)
for name,script in scripts.items():manifest['files'].append(dict(path=name,sha256=sha(script),size=len(script)))
before[str(rootmanifest)]=read(rootmanifest)
after[str(rootmanifest)]=json.dumps(manifest,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
after.update({str(app/name):content for name,content in scripts.items()})
after[str(drop)]=b'[Service]\nEnvironment=XJ_ASSET_LIBRARY_DATA=/var/lib/xuanjun-saas-assets\n'
before[str(vhost)]=read(vhost)
assert b'/customer/center/api/asset-library/' not in before[str(vhost)]
anchor=b'location ^~ /customer/center/api/office-speech/'
location=b'''location ^~ /customer/center/api/asset-library/ {
    client_max_body_size 64m;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Xuanjun-Client-IP $remote_addr;
    proxy_set_header Connection close;
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_cache off;
    proxy_next_upstream off;
    proxy_read_timeout 90s;
    proxy_pass http://unix:/run/xuanjun-customer-api/office.sock;
}
'''
after[str(vhost)]=edit(before[str(vhost)],anchor,location+anchor)
assert (Path('/run/xuanjun-customer-api')/'office.sock').is_socket()
subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True,timeout=10)
digests={key:{name:sha(raw) for name,raw in files.items()} for key,files in [('before',before),('after',after)]}
payload=json.dumps(digests,sort_keys=True).encode()
if state.exists():
    assert read(state/'digests.json')==payload
else:
    with tempfile.TemporaryDirectory(dir=state.parent,prefix='.ocr-plan-') as temp:
        staging=Path(temp)/'plan'
        staging.mkdir(mode=0o700)
        for kind,table in [('before',before),('after',after)]:
            for name,raw in table.items():
                p=staging/kind/name.lstrip('/')
                p.parent.mkdir(parents=True,exist_ok=True)
                p.write_bytes(raw)
        (staging/'digests.json').write_bytes(payload)
        os.rename(staging,state)
PY
