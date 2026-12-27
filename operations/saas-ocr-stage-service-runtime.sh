#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,json,zipfile,subprocess,tempfile,os,pwd,shutil,sys,fcntl
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-deb831788b6599b1e678fb1105f154d785542d9e50880331feca541f57a49f44.zip')
weights=Path('/var/lib/xj-cloud-release-intake/saas-document-ocr-models-deb83178')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='deb831788b6599b1e678fb1105f154d785542d9e50880331feca541f57a49f44'
target=Path('/opt/xj-saas-document-ocr-deb83178')
lock=Path('/var/lib/xj-cloud-release-intake/saas-ocr-runtime.lock').open('ab')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
if target.exists() or target.is_symlink():raise SystemExit(170)
if shutil.disk_usage(target.parent).free<850_000_000:raise SystemExit(171)
with tempfile.TemporaryDirectory(dir=target.parent,prefix='.saas-ocr-runtime-') as tmp,zipfile.ZipFile(p) as z:
    parent=Path(tmp)
    account=pwd.getpwnam('xuanjun-customer')
    os.chown(parent,0,account.pw_gid)
    os.chmod(parent,0o750)
    root=parent/'payload'
    root.mkdir(mode=0o700)
    names=json.loads(z.read('archive-manifest.json'))['files']
    assert set(z.namelist())==set(names)|{'archive-manifest.json'}
    for name,expected in names.items():
        q=root/name
        raw=z.read(name)
        assert q.resolve().is_relative_to(root) and hashlib.sha256(raw).hexdigest()==expected
        q.parent.mkdir(parents=True,exist_ok=True)
        q.write_bytes(raw)
    models=root/'models'
    shutil.copytree(weights,models)
    manifest=json.loads((root/'services/ocr_engine/model_manifest.json').read_bytes())['model_set']['files']
    env={'PATH':'/usr/bin:/bin','PYTHONPATH':str(root/'deps'),'LANG':'C.UTF-8','OPENBLAS_NUM_THREADS':'1','OMP_NUM_THREADS':'1'}
    for key,item in manifest.items():
        q=models/item['filename']
        assert hashlib.sha256(q.read_bytes()).hexdigest()==item['sha256']
        env['OCR_'+key.upper()+'_MODEL_PATH']=str(q)
    env['OCR_MODEL_SHA256']=json.dumps({k:item['sha256'] for k,item in manifest.items()})
    fetch=subprocess.run([sys.executable,'-m','pip','--disable-pip-version-check','--no-cache-dir','install','--only-binary=:all:','--no-deps','--index-url','https://mirrors.aliyun.com/pypi/simple/','--retries','1','--timeout','12','--target',str(root/'deps'),'rapidocr==3.9.2','onnxruntime==1.31.0','opencv-python-headless==4.11.0.86','numpy==2.2.4',"pyclipper==1.4.0","six==1.17.0","shapely==2.2.0","pyyaml==6.0.5","pillow==12.1.1","tqdm==4.70.2","omegaconf==2.4.0","requests==2.34.2","colorlog==6.12.0","flatbuffers==26.12.11","packaging==26.4","protobuf==7.37.1","charset-normalizer==3.5.3","idna==3.22","urllib3==2.8.1","certifi==2026.11.20"],capture_output=True,timeout=100)
    if fetch.returncode:
        for i,pattern in enumerate((b'No space left',b'No matching distribution',b'Timed out',b'SSLError',b'ConnectionError',b'Permission denied',b'record',b'externally-managed',b'invalid wheel',b'HTTP error 403',b'404 Client Error',b'command not found',b'Killed')):
            if pattern.lower() in fetch.stderr.lower():raise SystemExit(145+i)
        raise SystemExit(131)
    account=pwd.getpwnam('xuanjun-customer')
    os.chown(root,account.pw_uid,account.pw_gid)
    for q in root.rglob('*'):
        if not q.is_symlink():os.chown(q,account.pw_uid,account.pw_gid)
    fake="""import cv2,numpy as np,sys
image=np.full((240,1100,3),255,dtype=np.uint8)
cv2.putText(image,'XUANJUN OCR SYNTHETIC TEST 1234567890',(28,125),cv2.FONT_HERSHEY_SIMPLEX,1.35,(0,0,0),3,cv2.LINE_AA)
ok,data=cv2.imencode('.png',image)
assert ok
sys.stdout.buffer.write(data.tobytes())
"""
    command=['/usr/sbin/runuser','-u','xuanjun-customer','--','/usr/bin/python3','-B']
    image=subprocess.run(command+['-c',fake],cwd=root,env=env,capture_output=True,timeout=15)
    if image.returncode:
        if b'libGL.so' in image.stderr:raise SystemExit(136)
        if b'No module named' in image.stderr:raise SystemExit(137)
        raise SystemExit(132)
    result=subprocess.run(command+['-m','services.ocr_engine.document_worker'],input=image.stdout,cwd=root,env=env,capture_output=True,timeout=45)
    if result.returncode:
        if b'No module named' in result.stderr:raise SystemExit(138)
        if b'libGL.so' in result.stderr:raise SystemExit(139)
        raise SystemExit(133)
    lines=json.loads(result.stdout)
    if ' '.join(row['text'] for row in lines)!='XUANJUN OCR SYNTHETIC TEST 1234567890':raise SystemExit(134)
    vars={'XJ_DOCUMENT_OCR_HOME':str(target),'XJ_DOCUMENT_OCR_PYTHON':'/usr/bin/python3','PYTHONPATH':str(target/'deps')}
    for key,value in env.items():
        if key.startswith('OCR_'):vars[key]=value.replace(str(root),str(target))
    (root/'runtime-env.json').write_bytes(json.dumps(vars,sort_keys=True).encode())
    for current,dirs,files in os.walk(root):
        os.chown(current,0,account.pw_gid)
        os.chmod(current,0o750)
        for name in files:
            q=Path(current)/name
            assert not q.is_symlink()
            os.chown(q,0,account.pw_gid)
            os.chmod(q,0o640)
    os.rename(root,target)
    assert target.is_dir() and all(hashlib.sha256((target/k).read_bytes()).hexdigest()==v for k,v in names.items())
PY
