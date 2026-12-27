#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import os,stat,tempfile,hashlib,json,zipfile,fcntl,subprocess,time
app=Path('/usr/local/lib/xuanjun-customer-center')
manifest=app/'CUSTOMER_MANIFEST.json'
key='deploy/pr122-customer-center/ui/app.js'
target=app/key
state=Path('/var/lib/xj-cloud-release-intake/saas-v5-asset-entry-53773093')
zip_path=Path('/srv/xj-shanghai-publish/registered-incoming/ops-53773093bdd8dd25752feb73b7b32758453280512cc1756d72c73120628cc989.zip')
def sha(raw):return hashlib.sha256(raw).hexdigest()
assert sha(zip_path.read_bytes())=='53773093bdd8dd25752feb73b7b32758453280512cc1756d72c73120628cc989'
with zipfile.ZipFile(zip_path) as z:
    assert z.namelist()==['v5-asset-library-entry.js']
    insert=z.read(z.namelist()[0]).rstrip()+b'\n'
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert target.resolve()==target and manifest.resolve()==manifest
raw_m=manifest.read_bytes()
rows=json.loads(raw_m)
entry=[r for r in rows['files'] if r['path']==key]
assert len(entry)==1
old=target.read_bytes()
assert entry[0]['sha256']==sha(old) and entry[0]['size']==len(old)
anchor=b'local.click()\nvideo.mountVideoSteps()\ndialog.showModal()'
updated=b'local.click()\nvideo.mountVideoSteps()\n'+insert+b'dialog.showModal()'
assert old.count(anchor)==1 and old.count(insert)==0
mounted=old.replace(anchor,updated,1)
assert mounted.count(updated)==1 and mounted.replace(updated,anchor,1)==old
with tempfile.NamedTemporaryFile(suffix='.js') as f:
    f.write(mounted);f.flush()
    subprocess.run(['node','--check',f.name],check=True,capture_output=True,timeout=10)
entry[0].update(size=len(mounted),sha256=sha(mounted))
modified=json.dumps(rows,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
def get(route):
    return subprocess.check_output(['/usr/bin/curl','-fsS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin'+route],stderr=subprocess.PIPE,timeout=12)
url='/customer/center/app.js'
market='/api/public/saas/catalog/v1'
price=json.loads(get(market))
assert get(url)==old
assert any(r['key']=='asset-library' and r['listed'] and not r['checkoutEnabled'] for r in price['items'])
files={'app.js':old,'CUSTOMER_MANIFEST.json':raw_m}
if state.exists():
    assert state.resolve()==state and all((state/n).read_bytes()==raw for n,raw in files.items())
else:
    with tempfile.TemporaryDirectory(dir=state.parent,prefix='.v5-asset-') as tmp:
        s=Path(tmp)/'before'
        s.mkdir(mode=0o700)
        for n,raw in files.items():(s/n).write_bytes(raw)
        os.rename(s,state)
def put(p,b):
    st=p.stat()
    with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
        os.fchown(f.fileno(),st.st_uid,st.st_gid)
        os.fchmod(f.fileno(),stat.S_IMODE(st.st_mode))
        f.write(b);f.flush();os.fsync(f.fileno())
    os.replace(f.name,p)
try:
    put(target,mounted)
    put(manifest,modified)
    for _ in range(12):
        if get(url)==mounted:break
        time.sleep(.25)
    else:raise RuntimeError('Public readback differs')
    assert json.loads(get(market))==price
except BaseException:
    if manifest.read_bytes()==modified:put(manifest,raw_m)
    if target.read_bytes()==mounted:put(target,old)
    raise
PY
