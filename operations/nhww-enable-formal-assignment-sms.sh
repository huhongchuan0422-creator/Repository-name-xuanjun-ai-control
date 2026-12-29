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
server=root/'case-notices.mjs'
saved={server:server.read_bytes()}
def replace(src,old,new):
    if src.count(old)!=1:
        raise SystemExit('NHWW_ACCEPTANCE_ANCHOR_MISMATCH')
    return src.replace(old,new,1)
app=replace(saved[server].decode(),'const smsTarget=(accountId,caseId)=>{','const smsTarget=(accountId,caseId,formalAssignment=false)=>{')
app=replace(app,"  return person?.name==='三中回响短信验收'", """  if(formalAssignment)return /^1[3-9][0-9]{9}$/.test(phone)?phone:null;
  return person?.name==='三中回响短信验收'""")
app=replace(app,'smsTarget(row.account_id,row.case_id)', "smsTarget(row.account_id,row.case_id,row.event_key.startsWith('assignment-sms:'))")
app=replace(app,"  if(sendStaffSms)for(const id of added){\n   if(smsTarget(id))addSms.run(c.id,eventKey,id,c.stage);\n  }", """  const currentEvent=c.events?.at(-1);
  if(sendStaffSms&&eventKey.startsWith('step:')&&currentEvent?.action==='assign'&&c.stage!=='待交办'){
   const recipients=new Set();
   for(const id of added){
    const phone=smsTarget(id,c.id,true);
    if(!phone||recipients.has(phone))continue;
    recipients.add(phone);
    addSms.run(c.id,'assignment-sms:'+eventKey,id,c.stage);
   }
  }""")
updated={server:app.encode()}
subprocess.run([sys.argv[1],'--input-type=module','--check','-'],input=updated[server],check=True)
start=app.index(' function commit(c,eventKey,plan,before,after,parentReply=false){')
end=app.index(' function summary(c){',start)
probe="""
const assert=(await import('node:assert/strict')).default;
const queued=[],calls=[];
const addSms={run:(...args)=>queued.push(args)};
const smsTarget=(id,caseId,formal)=>{calls.push(formal);return id===4?null:id===3?'13900000000':'13800000000';};
const sendStaffSms=true,isSmsAcceptance=()=>false,record=()=>{};
"""+app[start:end]+"""
const c={id:'synthetic',stage:'待回复',events:[{action:'assign'}]};
commit(c,'step:1',null,[9],[9,1,2,3,4]);
assert.deepEqual(queued.map(row=>row.slice(1,3)),[['assignment-sms:step:1',1],['assignment-sms:step:1',3]]);
assert.ok(calls.every(Boolean));
commit(c,'submit',null,[],[1]);
commit({...c,stage:'待交办'},'step:2',null,[],[1]);
commit({...c,events:[{action:'reply-submit'}]},'step:3',null,[],[1]);
assert.equal(queued.length,2);
"""
subprocess.run([sys.argv[1],'--input-type=module','-'],input=probe.encode(),check=True)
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
print('Formal assignment SMS enabled for new eligible assignees')
PY
