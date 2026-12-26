#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import fcntl,json,zipfile,subprocess,tempfile,os
app=Path('/usr/local/lib/xuanjun-customer-center')
release=Path('/var/lib/xj-cloud-release-intake/saas-office-code-ab7aea5a')
package=Path('/srv/xj-shanghai-publish/registered-incoming/ops-ab7aea5aee440989a2a586a8a5927fa99950343fbc1171e705a6e8409683555d.zip')
def digest(raw):return sha256(raw).hexdigest()
assert digest(package.read_bytes())=='ab7aea5aee440989a2a586a8a5927fa99950343fbc1171e705a6e8409683555d'
prefix='saas-1226/speech-integration/'
with zipfile.ZipFile(package) as z:
    manifest=json.loads(z.read('manifest.json'))
    def get(name):
        data=z.read(prefix+name)
        assert digest(data)==manifest[prefix+name]
        return data
    w=json.loads(get('next/workspace-delta.json'))
    h=json.loads(get('host/host-delta.json'))
    l=json.loads(get('host/listener-delta.json'))
    assert h['parent']==digest(get('next/workspace-delta.json'))
    assert l['parent']==digest(get('host/host-delta.json'))
    name='scripts/pr122_customer_http.py'
    steps=[w['edits'],{name:[[h['marker'],h['insert']+h['marker']]]},l['edits']]
    added={item['new']:get('host/'+Path(item['new']).name) for item in (h,l)}
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
manifest_bytes=(app/'CUSTOMER_MANIFEST.json').read_bytes()
manifest=json.loads(manifest_bytes)
rows={i['path']:i for i in manifest['files']}
assert len(rows)==len(manifest['files'])
assert not any(k in rows or (app/k).exists() for k in added)
original={}
for key in steps[0]:
    p=app/key
    assert p.resolve()==p and p.is_file()
    raw=p.read_bytes()
    assert rows[key]['sha256']==digest(raw) and rows[key]['size']==len(raw)
    original[key]=raw
candidate=dict(original)
def apply(files,edits,reverse=False):
    for key,replacements in edits.items():
        s=files[key].decode()
        for a,b in reversed(replacements) if reverse else replacements:
            if reverse:a,b=b,a
            assert s.count(a)==1
            s=s.replace(a,b,1)
        files[key]=s.encode()
for step in steps:apply(candidate,step)
restored=dict(candidate)
for step in reversed(steps):apply(restored,step,True)
assert restored==original
candidate.update(added)
for key,content in candidate.items():
    if key.endswith('.py'):compile(content,key,'exec')
    if key in rows:
        rows[key].update(size=len(content),sha256=digest(content))
    else:
        manifest['files'].append(dict(path=key,size=len(content),sha256=digest(content)))
assert len(candidate)==5
assert subprocess.run(['/usr/bin/systemctl','is-active','--quiet','xuanjun-customer-center.service']).returncode==0
candidate['CUSTOMER_MANIFEST.json']=json.dumps(manifest,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
original['CUSTOMER_MANIFEST.json']=manifest_bytes
payload={kind:{k:digest(v) for k,v in table.items()} for kind,table in [('before',original),('after',candidate)]}
evidence=json.dumps(payload,sort_keys=True).encode()
if release.exists():
    assert release.resolve()==release and (release/'digests.json').read_bytes()==evidence
    for kind,table in [('before',original),('after',candidate)]:
        assert all((release/kind/k).read_bytes()==v for k,v in table.items())
else:
    with tempfile.TemporaryDirectory(dir=release.parent,prefix='.office-plan-') as directory:
        stage=Path(directory)/'plan'
        stage.mkdir(mode=0o700)
        for kind,table in [('before',original),('after',candidate)]:
            for key,raw in table.items():
                p=stage/kind/key
                p.parent.mkdir(parents=True,exist_ok=True)
                p.write_bytes(raw)
        (stage/'digests.json').write_bytes(evidence)
        os.rename(stage,release)
PY
