#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,json,zipfile,subprocess,tempfile,os,pwd,shutil,sys
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-deb831788b6599b1e678fb1105f154d785542d9e50880331feca541f57a49f44.zip')
weights=Path('/var/lib/xj-cloud-release-intake/saas-document-ocr-models-deb83178')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='deb831788b6599b1e678fb1105f154d785542d9e50880331feca541f57a49f44'
with tempfile.TemporaryDirectory(dir='/var/tmp',prefix='saas-ocr-infer-') as tmp,zipfile.ZipFile(p) as z:
    root=Path(tmp)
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
    fetch=subprocess.run([sys.executable,'-m','pip','--disable-pip-version-check','install','--only-binary=:all:','--index-url','https://mirrors.aliyun.com/pypi/simple/','--retries','1','--timeout','12','--target',str(root/'deps'),'rapidocr==3.9.2','onnxruntime==1.31.0','opencv-python-headless==4.11.0.86','numpy==2.2.4'],capture_output=True,timeout=100)
    if fetch.returncode:
        for i,pattern in enumerate((b'No space left',b'No matching distribution',b'Timed out',b'SSLError',b'ConnectionError')):
            if pattern.lower() in fetch.stderr.lower():raise SystemExit(145+i)
        raise SystemExit(131)
    # RapidOCR also pulls the desktop OpenCV wheel. Select the headless build last.
    headless=subprocess.run([sys.executable,'-m','pip','--disable-pip-version-check','install','--only-binary=:all:','--index-url','https://mirrors.aliyun.com/pypi/simple/','--no-deps','--target',str(root/'cvdeps'),'opencv-python-headless==4.11.0.86'],capture_output=True,timeout=35)
    if headless.returncode:
        for i,pattern in enumerate((b'No space left',b'No matching distribution',b'Timed out',b'SSLError',b'ConnectionError')):
            if pattern.lower() in headless.stderr.lower():raise SystemExit(150+i)
        raise SystemExit(135)
    env['PYTHONPATH']=str(root/'cvdeps')+':'+env['PYTHONPATH']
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
PY
