#!/usr/bin/env bash
set -euo pipefail
exec 9>/run/lock/nhww-maintenance.lock
flock -n 9
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
/usr/bin/python3 - "$(readlink -e "/proc/$pid/exe")" <<'PY'
from pathlib import Path
import hashlib, os, re, subprocess, sys, tempfile, urllib.request

root = Path('/opt/nhww/current/public').resolve(strict=True)
js = root / 'live-scheme1.js'
before = js.read_text()
def replace_once(source, old, new):
    if source.count(old) != 1:
        raise SystemExit('PARENT_SMS_SOURCE_ANCHOR_MISMATCH')
    return source.replace(old, new, 1)

backend=root.parent/'backend'/'server.mjs'
server=replace_once(backend.read_text(), "  const administratorAction=Object.hasOwn(body,'adminReason');", """  if(body.action==='administrator-reply-and-close'){
   if(actualActor.person!==-1)return json(res,403,{ok:false,error:'仅超级管理员可以直接答复并办结。'});
   const text=typeof body.text==='string'?body.text.trim():'';
   const reason=typeof body.adminReason==='string'?body.adminReason.trim():'';
   if(!text||text.length>6000||!reason||reason.length>500||!Number.isSafeInteger(body.version))
    return json(res,400,{ok:false,error:'请填写答复及处理原因，再从最新详情提交。'});
   if(!['待回复','退回补充','待审核','待发布'].includes(c.stage)||replyVisible(c))
    return json(res,409,{ok:false,error:'当前事项不可直接答复并办结。'});
   const at=Date.now(),nodeIndex=c.flowCursor??0;
   const recordId=appendOrderedReply(c,actualActor,text,nodeIndex,at);
   const event={by:actualActor.name,accountId:actualActor.id,job:accountJob(actualActor),at,
    nodeIndex,flowVersion:c.flowSnapshot?.number,stage:'已办结',administrator:true,
    administratorReason:reason,recordId};
   c.stage='已办结';
   if(c.flowSnapshot?.nodes)c.flowCursor=c.flowSnapshot.nodes.length;
   (c.events??=[]).push({action:'publish',...event,publishedAt:at},{action:'close',...event});
   const contact=caseContact.get(c.id);
   let claimed=false;
   db.exec('BEGIN');
   try{
    db.prepare('UPDATE docs SET version=?,json=?,updated_at=? WHERE name=?')
     .run(d0.version+1,JSON.stringify(list),at,'cases');
    if(contact)claimed=Boolean(db.prepare("UPDATE case_submit_contacts SET reply_notice='unconfirmed' WHERE case_id=? AND reply_notice IS NULL").run(c.id).changes);
    audit(actualActor.id,'case_step',c.id+' administrator-reply-and-close');
    db.exec('COMMIT');
   }catch(error){db.exec('ROLLBACK');throw error;}
   if(claimed){
    const outcome=await publicAuth.notifyReply(c.id,contact.verified_phone);
    db.prepare('UPDATE case_submit_contacts SET reply_notice=? WHERE case_id=?').run(outcome,c.id);
   }
   return json(res,200,{ok:true,version:d0.version+1,case:caseForAccount(c,actualActor,accountJob(actualActor))});
  }
  const administratorAction=Object.hasOwn(body,'adminReason');""")
updated=replace_once(before,'function projectAdministratorDelegate(c){',"""function projectAdministratorDirectReply(c){
 if(entry!=='admin'||!signedInAdmin||page.id!=='P05'||!['待回复','退回补充','待审核','待发布'].includes(c.stage))return;
 const stack=document.querySelector('main .content-stack');
 if(!stack||stack.querySelector('#administrator-direct-reply'))return;
 const area=document.createElement('section');
 area.id='administrator-direct-reply';
 area.className='card';
 area.innerHTML='<h2>直接答复并办结</h2><button type="button" class="button secondary">填写答复</button><form hidden><label class="field">家长答复<textarea name="reply" required maxlength="6000"></textarea></label><label class="field">处理原因<textarea name="reason" required maxlength="500"></textarea></label><button class="button primary">发布答复并办结</button><p role="status"></p></form>';
 (stack.querySelector('#administrator-delegate')||stack.lastElementChild).after(area);
 const form=area.querySelector('form'),open=area.querySelector('button'),save=form.querySelector('button');
 const status=form.querySelector('[role=status]'),url='/nhww/api/cases/'+encodeURIComponent(c.id);
 open.onclick=()=>{form.hidden=false;open.hidden=true;form.elements.reply.focus();};
 form.onsubmit=async event=>{
  event.preventDefault();
  if(save.disabled)return;
  save.disabled=true;
  try{
   const snapshot=await get(url+'/admin-actions');
   if(snapshot.status!==200)throw Error(snapshot.json.error||'暂时无法读取当前事项。');
   const result=await get(url+'/steps',{method:'POST',headers:{'Content-Type':'application/json'},
     body:JSON.stringify({action:'administrator-reply-and-close',version:snapshot.json.version,
      text:form.elements.reply.value,adminReason:form.elements.reason.value})});
   if(result.status!==200||result.json.ok!==true)throw Error(result.json.error||'发布未完成。');
   location.reload();
  }catch(error){status.textContent=error.message;save.disabled=false;}
 };
}
function projectAdministratorDelegate(c){""")
updated=replace_once(updated,' projectAdministratorDelegate(c);',
 ' projectAdministratorDelegate(c);\n projectAdministratorDirectReply(c);')
raw = updated.encode()
version = hashlib.sha256(raw).hexdigest()[:16]
changes = {js: raw, backend: server.encode()}
for name in ('index.html', 'parent.html', 'admin.html', 'teacher.html'):
    file = root / name
    if not file.is_file():
        continue
    original = file.read_bytes()
    edited,count = re.subn(rb'live-scheme1\.js\?v=NHWW-[a-fA-F0-9]+',
                           b'live-scheme1.js?v=NHWW-'+version.encode(), original)
    if count != 1:
        raise SystemExit('PARENT_SMS_HTML_REFERENCE_MISMATCH')
    changes[file] = edited
subprocess.run([sys.argv[1], '--check', '-'], input=raw, check=True)
subprocess.run([sys.argv[1], '--input-type=module', '--check', '-'], input=server.encode(), check=True)
saved={file: file.read_bytes() for file in changes}
def write(file, data):
    info=file.stat()
    fd,temp=tempfile.mkstemp(prefix='.parent-sms-', dir=file.parent)
    try:
        with os.fdopen(fd,'wb') as stream:
            os.fchmod(stream.fileno(),info.st_mode & 0o777)
            os.fchown(stream.fileno(),info.st_uid,info.st_gid)
            stream.write(data);stream.flush();os.fsync(stream.fileno())
        os.replace(temp,file)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)
try:
    for file,data in changes.items():
        write(file,data)
    base='https://xuanjunai.xin/nhww/'
    subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=30)
    for asset,expected in [('admin.html',version.encode()),('live-scheme1.js?v=NHWW-'+version,b'projectAdministratorDirectReply')]:
        with urllib.request.urlopen(urllib.request.Request(base+asset,headers={'Cache-Control':'no-cache'}),timeout=8) as response:
            if expected not in response.read():
                raise RuntimeError('ADMIN_DIRECT_REPLY_READBACK_FAILED')
except Exception:
    for file,data in saved.items():
        write(file,data)
    subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=30)
    raise
print('Administrator direct reply deployed: '+version)
PY

