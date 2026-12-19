#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import json,hashlib,os,shutil
b=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-locale21-43a4d9ebbf28'
id=name+'-r2'
st=b/('.staging-'+id)
prev=b/'releases/pr122-orbit21-e0ea8925-r2'
orig=b/'releases'/name
assert (b/'current').resolve()==prev and not (b/'releases'/id).exists()
assert json.loads((b/'transactions'/(name+'.json')).read_bytes())['state']=='ROLLED_BACK'
if st.exists():
    assert st.resolve()==st and st.stat().st_uid==0
    r=json.loads((b/'transactions'/(id+'.json')).read_bytes())
    assert r['state']=='HOLD_PARTIAL' and r['release_id']==id and r['transaction_id']==id
    safe=[]
    for f in st.rglob('*'):
        assert f.resolve()==f
        if f.is_dir():continue
        k=f.relative_to(st)
        if k.parts[0]!='public':continue
        peer=orig/k
        assert peer.resolve()==peer and peer.is_file() and f.is_file() and f.stat().st_nlink==1
        assert f.stat().st_size<=peer.stat().st_size
        with f.open('rb') as a,peer.open('rb') as x:
            for chunk in iter(lambda:a.read(1048576),b''):assert chunk==x.read(len(chunk))
        safe.append(f)
    assert (b/'current').resolve()==prev and st.resolve()==st
    for f in safe:f.unlink()
size=sum(f.stat().st_size for f in (orig/'public').rglob('*') if f.is_file())
assert shutil.disk_usage(b).free>size+268435456
PY
