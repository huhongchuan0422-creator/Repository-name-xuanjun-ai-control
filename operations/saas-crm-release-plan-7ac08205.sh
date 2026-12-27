#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,json,os,subprocess,tempfile,zipfile
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/saas-crm-7ac08205')
vhost=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
names=('customer_followup_center.py','customer_followup_store.py')
drop=Path('/etc/systemd/system/xuanjun-customer-center.service.d/78-saas-customer-followup.conf')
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
zip_path=Path('/srv/xj-shanghai-publish/registered-incoming/ops-7ac082053f10e5ee0dc4beaf837e1f03757d5443ee8a8a2fa88959c10eecaf7d.zip')
assert sha(read(zip_path))=='7ac082053f10e5ee0dc4beaf837e1f03757d5443ee8a8a2fa88959c10eecaf7d'
with zipfile.ZipFile(zip_path) as archive:
    zip_manifest=json.loads(archive.read('manifest.json'))
    def get(name):
        raw=archive.read(name)
        assert sha(raw)==zip_manifest[name]
        return raw
    scripts={'scripts/'+name:get(name) for name in names}
    shared=get('asset_library_center.py')
    fragment=get('customer-followup-workspace.js').rstrip()+b'\n'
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
    (keys[0],b'\nSKU = ',"\nTITLES['customer-consulting-followup'] = '客户档案与跟进'\nSKU = ".encode('utf8')),
    (keys[1],b"from scripts.asset_library_center import PREFIX as ASSET_PREFIX, OPS as ASSET_OPS",b"from scripts.asset_library_center import PREFIX as ASSET_PREFIX, OPS as ASSET_OPS\nfrom scripts.customer_followup_center import PREFIX as CRM_PREFIX, OPS as CRM_OPS"),
    (keys[1],b"|{ASSET_PREFIX+op for op in ASSET_OPS}",b"|{ASSET_PREFIX+op for op in ASSET_OPS}|{CRM_PREFIX+op for op in CRM_OPS}"),
    (keys[2],b"                    if path.startswith(PREFIX+'api/asset-library/'):",b"""                    if path.startswith(PREFIX+'api/customer-followup/'):
                        if not getattr(self,'office_only',False):return self.reply(404,{})
                        self.close_connection=True
                        app.source_identity(self.connection,self.headers)
                        if app.deployment_profile not in (GEO_TRIAL,FULL):raise Denied('WORKSPACE_CHANGE')
                        _account_browser(self.headers)
                        from scripts import customer_followup_center
                        center=app.factory()
                        status,answer=customer_followup_center.dispatch(self,app,center)
                        return self.reply(status,answer)
                    if path.startswith(PREFIX+'api/asset-library/'):"""),
    (keys[2],b"'voice-orders','asset-library'):",b"'voice-orders','asset-library','customer-consulting-followup'):"),
    (keys[3],b"    if (keys.has('video-studio')) launch(",fragment+b"    if (keys.has('video-studio')) launch("),
    (keys[3],b"voice-orders|asset-library)$",b"voice-orders|asset-library|customer-consulting-followup)$"),
    (keys[3],"'asset-library':'创作素材库'}".encode(),"'asset-library':'创作素材库','customer-consulting-followup':'客户档案与跟进'}".encode())
]:
    p=str(app/name)
    after[p]=edit(after[p],old,new)
shared_name='scripts/asset_library_center.py'
original=read(app/shared_name)
assert sha(original)==rows[shared_name]['sha256']
candidate=edit(original,b"def private_store():\n    folder=Path(os.environ['XJ_ASSET_LIBRARY_DATA'])",b"def private_store(env_name='XJ_ASSET_LIBRARY_DATA',name='assets.sqlite'):\n    folder=Path(os.environ[env_name])")
candidate=edit(candidate,b"    file=folder/'assets.sqlite'",b"    file=folder/name\n    if file.parent!=folder:\n        raise ValueError('Invalid database filename')")
assert candidate==shared
keys=(*keys,shared_name)
before[str(app/shared_name)]=original
after[str(app/shared_name)]=shared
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
after[str(drop)]=b'[Service]\nEnvironment=XJ_CRM_FOLLOWUP_DATA=/var/lib/xuanjun-saas-crm-followup\n'
before[str(vhost)]=read(vhost)
assert b'/customer/center/api/customer-followup/' not in before[str(vhost)]
anchor=b'location ^~ /customer/center/api/office-speech/'
location=b'''location ^~ /customer/center/api/customer-followup/ {
    client_max_body_size 32000;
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
