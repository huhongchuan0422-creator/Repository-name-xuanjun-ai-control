#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import os,shutil,json,hashlib,stat
root=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-locale21-43a4d9ebbf28'
old=root/'releases/pr122-orbit21-e0ea8925-r2'
assert (root/'current').resolve()==old
prev=json.loads((root/'transactions'/(name+'.json')).read_bytes())
assert prev['state']=='ROLLED_BACK'
p=Path('/var/lib/xj-cloud-release-intake')/name
r=root/'transactions'/(name+'-r2.json')
assert not r.exists() or json.loads(r.read_bytes())['state'] in ('PREPARE_INTENT','HOLD_PARTIAL')
assert not (root/'releases'/(name+'-r2')).exists()
src=p/'source.tar.gz'
assert src.is_file() and src.resolve()==src
pin=json.loads((p/'bundle/source-pin.json').read_bytes())
assert src.stat().st_size==pin['source_archive_size']
h=hashlib.sha256()
with src.open('rb') as f:
    for chunk in iter(lambda:f.read(1048576),b''):h.update(chunk)
assert h.hexdigest()==pin['source_archive_sha256']
tmp=p.with_name(name+'-r2')/'source.tar.gz'
assert tmp.resolve()==tmp and tmp.is_file() and tmp.stat().st_uid==0 and tmp.stat().st_nlink==1
assert tmp.stat().st_size<=src.stat().st_size and tmp.stat().st_size>0
with src.open('rb') as a,tmp.open('rb') as b:
    for x in iter(lambda:b.read(1048576),b''):assert x==a.read(len(x))
assert (root/'current').resolve()==old
tmp.unlink()
PY
