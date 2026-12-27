#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,subprocess,tempfile,os,stat,fcntl,sys,traceback,time
def report(t,e,tb):sys.exit(20+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=report
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')

from zipfile import ZipFile
artifact=Path('/srv/xj-shanghai-publish/registered-incoming/ops-64a28228f2ab85fdf4bc0a200f78e2828716016a64398bd77ea97125b69a1429.zip')
assert hashlib.sha256(artifact.read_bytes()).hexdigest()=='64a28228f2ab85fdf4bc0a200f78e2828716016a64398bd77ea97125b69a1429'
with ZipFile(artifact) as z:
    assert set(z.namelist())=={'document-date-ranges.js','document-dates-workspace.js'}
    core=z.read('document-date-ranges.js').decode('utf8')
    view=z.read('document-dates-workspace.js').decode('utf8')
export="if(typeof module==='object')module.exports={inspectDocumentDateRanges}"
assert core.count(export)==1
core=core.replace(export,'',1).rstrip()
launch="    if (keys.has('video-studio')) launch("
edits={
'scripts/saas_bundle_access.py':[("\nSKU = ","\nTITLES['document-dates'] = '文档日期检查'\nSKU = ")],
'scripts/pr122_customer_http.py':[("for key in ('geo','video-studio','chapter-editor','speech-to-text','meeting','document-ocr'):", "for key in ('geo','video-studio','chapter-editor','speech-to-text','meeting','document-ocr','document-dates'):")],
'deploy/pr122-customer-center/ui/app.js':[
 ('^#saas-buy=(geo|chapter-editor|video-studio|speech-to-text|meeting|document-ocr)$','^#saas-buy=(geo|chapter-editor|video-studio|speech-to-text|meeting|document-ocr|document-dates)$'),
 ("'document-ocr':'图片文字识别'}","'document-ocr':'图片文字识别','document-dates':'文档日期检查'}"),
 (launch,core+'\n'+view.rstrip()+'\n'+launch)]}
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
mf=root/'CUSTOMER_MANIFEST.json'
raw_manifest=mf.read_bytes()
document=json.loads(raw_manifest)
manifest={x['path']:x for x in document['files']}
before={mf:raw_manifest}
after={}
for path,changes in edits.items():
    raw=(root/path).read_bytes()
    assert hashlib.sha256(raw).hexdigest()==manifest[path]['sha256']
    data=raw.decode()
    for a,b in changes:
        assert data.count(a)==1
        data=data.replace(a,b,1)
    reversed_data=data
    for a,b in reversed(changes):
        assert reversed_data.count(b)==1
        reversed_data=reversed_data.replace(b,a,1)
    assert reversed_data.encode()==raw
    if path.endswith('.py'):compile(data,path,'exec')
    else:
        with tempfile.NamedTemporaryFile(suffix='.js') as probe:
            probe.write(data.encode());probe.flush()
            subprocess.run(['node','--check',probe.name],check=True,capture_output=True,timeout=10)
    before[root/path]=raw
    after[root/path]=data.encode()
    manifest[path].update(size=len(after[root/path]),sha256=hashlib.sha256(after[root/path]).hexdigest())
after[mf]=json.dumps(document,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
raise SystemExit(0)
state=Path('/var/lib/xj-cloud-release-intake/saas-document-dates-64a28228-backup')
with tempfile.TemporaryDirectory(dir=state.parent,prefix='.ocr-start-') as scratch:
    p=Path(scratch)/'saved';p.mkdir(mode=0o700)
    for path,raw in before.items():
        (p/path.name).write_bytes(raw)
    if state.exists():
        assert state.resolve()==state and all((state/path.name).read_bytes()==raw for path,raw in before.items())
    else:os.rename(p,state)
def run(*args):
    return subprocess.check_output(args,stderr=subprocess.PIPE,timeout=22)
def read_market():
    return json.loads(run('/usr/bin/curl','-fsS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin/api/public/saas/catalog/v1'))
def write(path,raw):
    assert path.resolve()==path and path.is_file()
    st=path.stat()
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
        os.fchown(f.fileno(),st.st_uid,st.st_gid)
        os.fchmod(f.fileno(),stat.S_IMODE(st.st_mode))
        f.write(raw);f.flush();os.fsync(f.fileno())
    os.replace(f.name,path)
price=read_market()
assert not any(row['checkoutEnabled'] for row in price['items'] if row['key']=='document-dates')
changed=[]
unit='xuanjun-customer-center.service'
try:
    for path,raw in after.items():
        assert path.read_bytes()==before[path]
        write(path,raw);changed.append(path)
    run('/usr/bin/systemctl','restart',unit)
    run('/usr/bin/systemctl','is-active','--quiet',unit)
    for _ in range(30):
        if Path('/run/xuanjun-customer-api/office.sock').is_socket():break
        time.sleep(.2)
    assert Path('/run/xuanjun-customer-api/office.sock').is_socket()
    for index,key in enumerate(('speech-to-text','meeting','document-ocr','document-dates')):
        status=run('/usr/bin/curl','-sS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','-o','/dev/null','-w','%{http_code} %{redirect_url}',f'https://xuanjunai.xin/customer/checkout/start/{key}/')
        if status!=f'303 https://xuanjunai.xin/customer/center/#saas-buy={key}'.encode():
            raise SystemExit(150+index*10+{b'303':1,b'403':2,b'404':3,b'502':4}.get(status[:3],9))
    assert read_market()==price
except BaseException:
    for path in reversed(changed):
        assert path.read_bytes()==after[path]
        write(path,before[path])
    run('/usr/bin/systemctl','restart',unit)
    raise
PY
