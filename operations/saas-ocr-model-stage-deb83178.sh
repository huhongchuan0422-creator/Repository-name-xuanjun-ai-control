#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256,file_digest
from urllib.request import urlopen
from zipfile import ZipFile
import json,os,shutil,tempfile,fcntl
root=Path('/var/lib/xj-cloud-release-intake')
artifact=Path('/srv/xj-shanghai-publish/registered-incoming/ops-deb831788b6599b1e678fb1105f154d785542d9e50880331feca541f57a49f44.zip')
target=root/'saas-document-ocr-models-deb83178'
assert sha256(artifact.read_bytes()).hexdigest()=='deb831788b6599b1e678fb1105f154d785542d9e50880331feca541f57a49f44'
name='services/ocr_engine/model_manifest.json'
with ZipFile(artifact) as z:
    raw=z.read(name)
    assert sha256(raw).hexdigest()==json.loads(z.read('archive-manifest.json'))['files'][name]
    models=json.loads(raw)['model_set']['files']
assert set(models)=={'det','cls','rec'}
lock=(root/'saas-ocr-stage.lock').open('ab')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
def verify(model_dir):
    for item in models.values():
        path=model_dir/item['filename']
        assert path.parent==model_dir and path.resolve()==path and path.is_file()
        with path.open('rb') as f:assert file_digest(f,'sha256').hexdigest()==item['sha256']
if target.exists():
    verify(target)
    raise SystemExit(0)
if shutil.disk_usage(root).free<120_000_000:raise SystemExit(131)
with tempfile.TemporaryDirectory(prefix='.ocr-model-',dir=root) as temp:
    stage=Path(temp)/'models'
    stage.mkdir(mode=0o700)
    for i,item in enumerate(models.values()):
        path=stage/item['filename']
        assert path.parent==stage and item['url'].startswith('https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.9.2/')
        try:
            with urlopen(item['url'],timeout=18) as stream,path.open('xb') as out:
                count=0
                while chunk:=stream.read(1024*1024):
                    count+=len(chunk)
                    if count>55_000_000:raise SystemExit(135+i)
                    out.write(chunk)
        except OSError:raise SystemExit(141+i)
    verify(stage)
    os.rename(stage,target)
    verify(target)
PY
