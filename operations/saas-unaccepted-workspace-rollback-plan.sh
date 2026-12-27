#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,hashlib,json,os,subprocess,tempfile
base=Path('/var/lib/xj-cloud-release-intake')
app=Path('/usr/local/lib/xuanjun-customer-center')
vhost=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
plan=base/'saas-unaccepted-workspace-withdrawal'
office=base/'saas-office-code-ab7aea5a'
crm=base/'saas-crm-7ac08205'
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
def sha(b):return hashlib.sha256(b).hexdigest()
def read(path):
    assert path.resolve()==path and path.is_file()
    return path.read_bytes()
def from_plan(directory,kind,path):
    key=str(path)
    records=json.loads(read(directory/'digests.json'))
    raw=read(directory/kind/key.lstrip('/'))
    assert sha(raw)==records[kind][key]
    return raw
mf=app/'CUSTOMER_MANIFEST.json'
current=read(mf)
manifest=json.loads(current)
rows={i['path']:i for i in manifest['files']}
assert len(rows)==len(manifest['files'])
before={str(mf):current}
after={}
for name in ('scripts/pr122_customer_http.py','scripts/saas_bundle_access.py','deploy/pr122-customer-center/ui/app.js'):
    path=app/name
    actual=read(path)
    assert actual==from_plan(crm,'after',path)
    records=json.loads(read(office/'digests.json'))
    original=read(office/'before'/name)
    assert sha(original)==records['before'][name] and sha(actual)==rows[name]['sha256']
    before[str(path)]=actual
    after[str(path)]=original
    rows[name].update(sha256=sha(original),size=len(original))
workspace={
 'scripts/office_center.py':office,
 'scripts/office_listener.py':crm,
 'scripts/document_ocr_center.py':base/'saas-ocr-release-63b02db3',
 'scripts/voice_order_center.py':base/'saas-voice-orders-6b9d3b32',
 'scripts/voice_order_draft.py':base/'saas-voice-orders-6b9d3b32',
 'scripts/voice_order_commit.py':base/'saas-voice-orders-6b9d3b32',
 'scripts/asset_library_store.py':base/'saas-assets-cca7790f',
 'scripts/asset_library_center.py':crm,
 'scripts/customer_followup_store.py':crm,
 'scripts/customer_followup_center.py':crm,
}
for name,source in workspace.items():
    path=app/name
    raw=read(path)
    expected=(json.loads(read(source/'digests.json'))['after'][name] if source==office else sha(from_plan(source,'after',path)))
    assert sha(raw)==expected==rows[name]['sha256']
    before[str(path)]=raw
manifest['files']=[r for r in manifest['files'] if r['path'] not in workspace]
after[str(mf)]=json.dumps(manifest,sort_keys=True,ensure_ascii=False,separators=(',',':')).encode()+b'\n'
drops=Path('/etc/systemd/system/xuanjun-customer-center.service.d')
for name,source in [('75-saas-office-speech.conf',office),('76-saas-document-ocr.conf',base/'saas-ocr-release-63b02db3'),
                    ('77-saas-asset-library.conf',base/'saas-assets-cca7790f'),('78-saas-customer-followup.conf',crm)]:
    path=drops/name
    raw=read(path)
    if source==office:
        assert sha(raw)==json.loads(read(office/'runtime-plan/sha.json'))['service-after']
    else:assert raw==from_plan(source,'after',path)
    before[str(path)]=raw
def undo_insertion(actual,old,new):
    pos=0
    while pos<len(old) and old[pos]==new[pos]:pos+=1
    delta=len(new)-len(old)
    assert delta>0 and new[:pos]+new[pos+delta:]==old
    addition=new[pos:pos+delta]
    assert actual.count(addition)==1
    return actual.replace(addition,b'',1)
raw=read(vhost)
before[str(vhost)]=raw
for directory in (crm,base/'saas-assets-cca7790f',base/'saas-voice-orders-6b9d3b32',base/'saas-ocr-release-63b02db3'):
    raw=undo_insertion(raw,from_plan(directory,'before',vhost),from_plan(directory,'after',vhost))
rplan=office/'runtime-plan'
rproof=json.loads(read(rplan/'sha.json'))
old,new=read(rplan/'nginx-before'),read(rplan/'nginx-after')
assert sha(old)==rproof['nginx-before'] and sha(new)==rproof['nginx-after']
raw=undo_insertion(raw,old,new)
after[str(vhost)]=raw
for fragment in (b'/api/office-speech/',b'/api/document-ocr/',b'/api/voice-orders/',b'/api/asset-library/',b'/api/customer-followup/'):
    assert fragment not in raw
for name,data in after.items():
    if name.endswith('.py'):compile(data,name,'exec')
with tempfile.NamedTemporaryFile(suffix='.js') as f:
    f.write(after[str(app/'deploy/pr122-customer-center/ui/app.js')]);f.flush()
    subprocess.run(['node','--check',f.name],check=True,capture_output=True,timeout=10)
subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True,timeout=10)
proof=json.dumps({kind:{p:sha(b) for p,b in data.items()} for kind,data in [('before',before),('after',after)]},sort_keys=True).encode()
if plan.exists():
    assert read(plan/'digests.json')==proof
else:
    with tempfile.TemporaryDirectory(dir=base,prefix='.saas-withdraw-') as scratch:
        staged=Path(scratch)/'plan'
        staged.mkdir(mode=0o700)
        for kind,files in [('before',before),('after',after)]:
            for name,raw in files.items():
                dst=staged/kind/name.lstrip('/')
                dst.parent.mkdir(parents=True,exist_ok=True)
                dst.write_bytes(raw)
        (staged/'digests.json').write_bytes(proof)
        os.rename(staged,plan)
PY
