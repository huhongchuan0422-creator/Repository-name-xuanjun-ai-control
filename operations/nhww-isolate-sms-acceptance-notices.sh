#!/usr/bin/env bash
set -euo pipefail
exec 9>/run/lock/nhww-maintenance.lock
flock -n 9
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
/usr/bin/python3 - "$(readlink -e "/proc/$pid/exe")" <<'PY'
from pathlib import Path
import hashlib, os, subprocess, sys, tempfile, time, urllib.request, json

root=Path('/opt/nhww/current/backend').resolve(strict=True)
server=root/'server.mjs'
notices=root/'case-notices.mjs'
saved={file:file.read_bytes() for file in (server,notices)}
def replace(src,old,new):
    if src.count(old)!=1:
        raise SystemExit('NHWW_ACCEPTANCE_ANCHOR_MISMATCH')
    return src.replace(old,new,1)
app=replace(saved[server].decode(),
    'const caseNotices=createCaseNotices(db,{peopleFor,json,canNotifyCurrent,sendStaffSms});',
    """const isSmsAcceptance=c=>c.situation==='三中回响短信验收：仅测试验证码、教师待办及家长答复。'&&Boolean(process.env.NC_SMS_ACCEPTANCE_RECIPIENT)&&caseContact.get(c.id)?.verified_phone===process.env.NC_SMS_ACCEPTANCE_RECIPIENT;
const caseNotices=createCaseNotices(db,{peopleFor,json,canNotifyCurrent,sendStaffSms,isSmsAcceptance});""")
queue=replace(saved[notices].decode(),
    'fetchImpl=fetch,sendStaffSms}',
    'fetchImpl=fetch,sendStaffSms,isSmsAcceptance=()=>false}')
queue=replace(queue,' function commit(c,eventKey,plan,before,after,parentReply=false){',
    """ function commit(c,eventKey,plan,before,after,parentReply=false){
  if(isSmsAcceptance(c)){
   const previous=new Set(before||[]);
   if(sendStaffSms)for(const id of after||[]){
    if(!previous.has(id)&&smsTarget(id))addSms.run(c.id,eventKey,id,c.stage);
   }
   return;
  }""")
updated={server:app.encode(),notices:queue.encode()}
for data in updated.values():
    subprocess.run([sys.argv[1],'--input-type=module','--check','-'],input=data,check=True)
def write(file,data):
    info=file.stat()
    fd,name=tempfile.mkstemp(prefix='.staff-sms-',dir=root)
    try:
        with os.fdopen(fd,'wb') as stream:
            os.fchown(stream.fileno(),info.st_uid,info.st_gid)
            os.fchmod(stream.fileno(),info.st_mode&0o777)
            stream.write(data);stream.flush();os.fsync(stream.fileno())
        os.replace(name,file)
    finally:
        if os.path.exists(name):os.unlink(name)
def restart():
    subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=30)
try:
    for file,data in updated.items():write(file,data)
    restart()
    for _ in range(5):
        try:
            with urllib.request.urlopen('https://xuanjunai.xin/nhww/api/public/session',timeout=5) as response:
                state=json.load(response)
            if state.get('smsAvailable') is True and state.get('requireSubmissionPhone') is True:break
        except OSError:pass
        time.sleep(2)
    else:raise RuntimeError('NHWW_SMS_HEALTH_CHECK_FAILED')
except BaseException:
    for file,data in saved.items():write(file,data)
    restart()
    raise
print('Designated acceptance case uses only the approved SMS recipient')
PY
