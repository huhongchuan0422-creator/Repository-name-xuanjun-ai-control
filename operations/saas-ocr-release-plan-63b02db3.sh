#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,json,os,subprocess,tempfile,zipfile
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/saas-ocr-release-63b02db3')
runtime=Path('/opt/xj-saas-document-ocr-deb83178')
vhost=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
drop=Path('/etc/systemd/system/xuanjun-customer-center.service.d/76-saas-document-ocr.conf')
newname='scripts/document_ocr_center.py'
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
assert not drop.exists() and not drop.is_symlink()
assert not (app/newname).exists() and not (app/newname).is_symlink()
assert (runtime/'services/ocr_engine/document_worker.py').is_file()
zip_path=Path('/srv/xj-shanghai-publish/registered-incoming/ops-63b02db366fa9fd2c48bcbaa876637258d29d1c3e44565fded77597d4fff72ae.zip')
assert sha(read(zip_path))=='63b02db366fa9fd2c48bcbaa876637258d29d1c3e44565fded77597d4fff72ae'
with zipfile.ZipFile(zip_path) as archive:
    zip_manifest=json.loads(archive.read('archive-manifest.json'))['files']
    def get(name):
        raw=archive.read(name)
        assert sha(raw)==zip_manifest[name]
        return raw
    script=get(newname)
    fragment=get('document-ocr-workspace.js').rstrip()+b'\n'
manifest=parse(rootmanifest)
rows={item['path']:item for item in manifest['files']}
assert len(rows)==len(manifest['files']) and newname not in rows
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
    (keys[0],b'\nSKU = ',"\nTITLES['document-ocr'] = '图片文字识别'\nSKU = ".encode('utf8')),
    (keys[1],b"if self.command!='POST' or self.path not in {PREFIX+k for k in ROUTES}:",b"if self.command!='POST' or self.path not in ({PREFIX+k for k in ROUTES}|{'/customer/center/api/document-ocr/extract'}):"),
    (keys[2],b"                    if path.startswith(PREFIX+'api/office-speech/'):",b"""                    if path=='/customer/center/api/document-ocr/extract':
                        if not getattr(self,'office_only',False):return self.reply(404,{})
                        self.close_connection=True
                        app.source_identity(self.connection,self.headers)
                        if app.deployment_profile not in (GEO_TRIAL,FULL):raise Denied('WORKSPACE_CHANGE')
                        _account_browser(self.headers)
                        from scripts import document_ocr_center
                        center=app.factory()
                        status,answer=document_ocr_center.dispatch(self,app,center)
                        return self.reply(status,answer)
                    if path.startswith(PREFIX+'api/office-speech/'):"""),
    (keys[3],b"    if (keys.has('video-studio')) launch(",fragment+b"    if (keys.has('video-studio')) launch(")
]:
    p=str(app/name)
    after[p]=edit(after[p],old,new)
for name in keys:
    raw=after[str(app/name)]
    rows[name].update(sha256=sha(raw),size=len(raw))
for name in (*keys,newname):
    if name.endswith('.py'):
        compile(script if name==newname else after[str(app/name)],name,'exec')
with tempfile.NamedTemporaryFile(suffix='.js') as f:
    f.write(after[str(app/keys[3])]);f.flush()
    subprocess.run(['node','--check',f.name],check=True,capture_output=True,timeout=10)
manifest['files'].append(dict(path=newname,sha256=sha(script),size=len(script)))
before[str(rootmanifest)]=read(rootmanifest)
after[str(rootmanifest)]=json.dumps(manifest,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
after[str(app/newname)]=script
after[str(drop)]=b'[Service]\nEnvironment=XJ_DOCUMENT_OCR_HOME=/opt/xj-saas-document-ocr-deb83178\n'
before[str(vhost)]=read(vhost)
assert b'/customer/center/api/document-ocr/' not in before[str(vhost)]
anchor=b'location ^~ /customer/center/api/office-speech/'
location=b'''location = /customer/center/api/document-ocr/extract {
    client_max_body_size 8m;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Xuanjun-Client-IP $remote_addr;
    proxy_set_header Connection close;
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_cache off;
    proxy_next_upstream off;
    proxy_read_timeout 110s;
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
