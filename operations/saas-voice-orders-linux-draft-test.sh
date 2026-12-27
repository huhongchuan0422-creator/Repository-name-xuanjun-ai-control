#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile
import os,subprocess,tempfile,pwd
pin='8312be6521144724447a3f844cd4e2504be41812a38106150a49f2514892adba'
archive=Path('/srv/xj-shanghai-publish/registered-incoming/ops-'+pin+'.zip')
assert sha256(archive.read_bytes()).hexdigest()==pin
env={'PATH':'/usr/bin:/bin','LANG':'C.UTF-8','XJ_OFFICE_HOME':'/opt/xj-office-speech-ab7aea5a/saas-1226/speech-integration/host','XJ_OFFICE_PYTHON':'/usr/bin/python3'}
assert Path(env['XJ_OFFICE_HOME']).is_dir()
with tempfile.TemporaryDirectory(dir='/var/tmp',prefix='voice-orders-sh-') as tmp,ZipFile(archive) as z:
    p=Path(tmp)
    names={'voice_order_center.py','voice_order_draft.py','test_voice_order_draft.py','voice-orders.wav'}
    assert set(z.namelist())==names
    user=pwd.getpwnam('xuanjun-customer')
    os.chown(p,user.pw_uid,user.pw_gid)
    for name in names:
        q=p/name
        q.write_bytes(z.read(name))
        os.chown(q,user.pw_uid,user.pw_gid)
    code="""import sys,types,io
from pathlib import Path
from email.message import Message
from voice_order_center import ROUTE,dispatch
import voice_order_draft
sys.modules['scripts.voice_order_draft']=voice_order_draft
center=types.ModuleType('scripts.office_center')
calls=[]
center.single=lambda h,k:h.get(k)
def auth(_c,_app,*args):
    assert args[-1]=='voice-orders'
    calls.append(1)
    return {'tenantId':'tenant-fixture','projectId':'project-fixture','principalId':'buyer-fixture'}
center.resolve=auth
sys.modules['scripts.office_center']=center
audio=Path('voice-orders.wav').read_bytes()
headers=Message()
for name,value in {'Origin':'https://xuanjunai.xin','Sec-Fetch-Site':'same-origin','Content-Type':'audio/wav','Content-Length':str(len(audio)),'X-XJ-Revision':'1','X-CSRF-Token':'fixture','X-XJ-Project':'fixture','X-Desktop-Account':'fixture'}.items():headers[name]=value
req=types.SimpleNamespace(command='POST',path=ROUTE,headers=headers,rfile=io.BytesIO(audio),token=lambda:'fixture')
app=types.SimpleNamespace(origin='https://xuanjunai.xin')
status,data=dispatch(req,app,object())
assert status==200 and data['requiresConfirmation'] and len(calls)==2
assert data['lines'][0]=={'nameHint':'苹果','quantity':'3','unit':'箱'}
assert [row['quantity'] for row in data['lines']]==['3','1.5','101']
calls.clear()
req.rfile=io.BytesIO(audio)
def changes(*args):
    return {'tenantId': 'a' if not calls else 'b'} if calls.append(1) is None else {}
center.resolve=lambda *_: {'tenantId':str(len(calls))} if calls.append(1) is None else {}
assert dispatch(req,app,object(),recognize=lambda _:'三箱苹果')[0]==403
"""
    cmd=['/usr/sbin/runuser','-u',user.pw_name,'--','/usr/bin/python3','-B']
    proc=subprocess.run(cmd+['-m','unittest','test_voice_order_draft'],cwd=p,env=env,capture_output=True,timeout=10)
    if proc.returncode:raise SystemExit(131)
    proc=subprocess.run(cmd+['-c',code],cwd=p,env=env,capture_output=True,timeout=50)
    if proc.returncode:raise SystemExit(132)
PY
