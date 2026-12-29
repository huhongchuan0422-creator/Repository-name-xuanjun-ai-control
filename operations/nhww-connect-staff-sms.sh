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
expected={server:'ed4deda4fe09e762b237dfe02476035960f8033ddb15eebc0f3ee089094d5a21',
          notices:'f0f227eab038602a55557288c6be3c296078f5b24f8d9b697ad8cc69dec18908'}
for file, data in saved.items():
    if hashlib.sha256(data).hexdigest()!=expected[file]:
        raise SystemExit('NHWW_NOTICE_BASE_CHANGED')
def replace(src,old,new):
    if src.count(old)!=1:
        raise SystemExit('NHWW_NOTICE_ANCHOR_MISMATCH')
    return src.replace(old,new,1)

app=replace(saved[server].decode(), 'const caseNotices=createCaseNotices(db,{peopleFor,json,canNotifyCurrent});', """
const sendStaffSms=async message=>{
 const adapter=process.env.NC_PUBLIC_SMS_ADAPTER;
 if(!adapter?.startsWith('/'))throw new Error('SMS adapter unavailable');
 return (await import(adapter)).sendStaffTodo(message);
};
const caseNotices=createCaseNotices(db,{peopleFor,json,canNotifyCurrent,sendStaffSms});
""".strip())
queue=replace(saved[notices].decode(),
              'canNotifyCurrent=()=>true,env=process.env,fetchImpl=fetch}',
              'canNotifyCurrent=()=>true,env=process.env,fetchImpl=fetch,sendStaffSms}')
setup=r"""
 db.exec(`CREATE TABLE IF NOT EXISTS staff_sms_queue (
  case_id TEXT NOT NULL, event_key TEXT NOT NULL, account_id INTEGER NOT NULL,
  stage TEXT NOT NULL, state TEXT NOT NULL DEFAULT 'pending',
  UNIQUE(case_id,event_key,account_id)
 ); UPDATE staff_sms_queue SET state='unknown' WHERE state='sending';`);
 const acceptanceAccount=db.prepare('SELECT 1 FROM acceptance_staff_accounts WHERE account_id=?');
 const smsTarget=accountId=>{
  const person=people().find(p=>p.accountId===accountId);
  const phone=String(person?.phone??'').trim();
  return person?.name==='三中回响短信验收'&&phone===env.NC_SMS_ACCEPTANCE_RECIPIENT&&/^1[3-9][0-9]{5}9893$/.test(phone)&&acceptanceAccount.get(accountId)?phone:null;
 };
 const addSms=db.prepare('INSERT OR IGNORE INTO staff_sms_queue(case_id,event_key,account_id,stage) VALUES(?,?,?,?)');
 const smsRows=db.prepare("SELECT * FROM staff_sms_queue WHERE state='pending' ORDER BY rowid LIMIT 20");
 const claimSms=db.prepare("UPDATE staff_sms_queue SET state='sending' WHERE case_id=? AND event_key=? AND account_id=? AND state='pending'");
 const finishSms=db.prepare("UPDATE staff_sms_queue SET state=? WHERE case_id=? AND event_key=? AND account_id=? AND state='sending'");
 let smsWorking=false;
 async function pumpStaffSms(){
  if(!sendStaffSms||smsWorking)return;
  smsWorking=true;
  try{
   for(const row of smsRows.all()){
    const key=[row.case_id,row.event_key,row.account_id];
    if(!claimSms.run(...key).changes)continue;
    const phone=smsTarget(row.account_id);
    if(!phone||!canNotifyCurrent({...row,kind:'todo'})){finishSms.run('superseded',...key);continue;}
    try{
     const result=await sendStaffSms({phone});
     finishSms.run(result?.ok===true?'accepted':'failed',...key);
    }catch{finishSms.run('unknown',...key);}
   }
  }finally{smsWorking=false;}
 }
"""
queue=replace(queue,' function record(c,eventKey,kind,ids){',setup+' function record(c,eventKey,kind,ids){')
queue=replace(queue,"  record(c,eventKey,'todo',(after||[]).filter(id=>!previous.has(id)));","""  const added=(after||[]).filter(id=>!previous.has(id));
  record(c,eventKey,'todo',added);
  if(sendStaffSms)for(const id of added){
   if(smsTarget(id))addSms.run(c.id,eventKey,id,c.stage);
  }""")
queue=replace(queue,' async function pump(){',' async function pump(){\n  await pumpStaffSms();')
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
print('Teacher SMS connected for dedicated acceptance identity')
PY
