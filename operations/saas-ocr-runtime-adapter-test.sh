#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,json,os,tempfile,pwd,subprocess,sys
bundle=Path('/srv/xj-shanghai-publish/registered-incoming/ops-75026bf95c5849941c95db816d8aa5173065bad7efc8398151b91533247fc69c.zip')
assert hashlib.sha256(bundle.read_bytes()).hexdigest()=='75026bf95c5849941c95db816d8aa5173065bad7efc8398151b91533247fc69c'
home=Path('/opt/xj-saas-document-ocr-deb83178')
assert home.resolve()==home and home.is_dir()
env={'PATH':'/usr/bin:/bin','LANG':'C.UTF-8','PYTHONPATH':str(home/'deps'),'XJ_DOCUMENT_OCR_HOME':str(home)}
reader='scripts/document_ocr_center.py'
with tempfile.TemporaryDirectory(dir='/var/tmp',prefix='ocr-center-adapter-') as tmp,zipfile.ZipFile(bundle) as z:
    proof=json.loads(z.read('archive-manifest.json'))
    adapter=z.read(reader)
    assert hashlib.sha256(adapter).hexdigest()==proof['files'][reader]
    p=Path(tmp)/'document_ocr_center.py'
    p.write_bytes(adapter)
    user=pwd.getpwnam('xuanjun-customer')
    os.chown(tmp,user.pw_uid,user.pw_gid)
    os.chown(p,user.pw_uid,user.pw_gid)
    test="""import sys,os,io,types
from pathlib import Path
from email.message import Message
import cv2,numpy as np
from document_ocr_center import ROUTE,dispatch
raw=np.full((240,1100,3),255,dtype=np.uint8)
cv2.putText(raw,'XUANJUN OCR SYNTHETIC TEST 1234567890',(28,125),cv2.FONT_HERSHEY_SIMPLEX,1.35,(0,0,0),3,cv2.LINE_AA)
ok,img=cv2.imencode('.png',raw)
assert ok
image=img.tobytes()
origin='https://xuanjunai.xin'
scope={'tenantId':'tenant-fixture','projectId':'project-fixture','revision':1}
calls=[]
center=types.ModuleType('scripts.office_center')
center.single=lambda headers,name:headers.get(name)
def authorized(c,app,*args):
    assert args[-1]=='document-ocr'
    calls.append(1)
    return scope
center.resolve=authorized
sys.modules['scripts.office_center']=center
headers=Message()
for k,v in {'Origin':origin,'Sec-Fetch-Site':'same-origin','Content-Type':'image/png','Content-Length':str(len(image)),'X-XJ-Revision':'1','X-CSRF-Token':'fixture','X-XJ-Project':'fixture','X-Desktop-Account':'fixture'}.items():headers[k]=v
request=types.SimpleNamespace(command='POST',path=ROUTE,rfile=io.BytesIO(image),headers=headers,token=lambda:'fixture')
app=types.SimpleNamespace(origin=origin)
status,out=dispatch(request,app,object())
assert status==200 and len(calls)==2
assert ' '.join(line['text'] for line in out['lines'])=='XUANJUN OCR SYNTHETIC TEST 1234567890'
"""
    result=subprocess.run(['/usr/sbin/runuser','-u',user.pw_name,'--','/usr/bin/python3','-B','-c',test],cwd=tmp,env=env,capture_output=True,timeout=75)
    if result.returncode:raise SystemExit(131)
PY
