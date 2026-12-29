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

support = r"""
  let smsPolicy=null,smsPolicyRequest,smsFields,smsSending=false,smsNextSend=0;
  const syncSmsPolicy=()=>{
   if(smsPolicyRequest)return smsPolicyRequest;
   smsPolicyRequest=get('/nhww/api/public/session').then(result=>{
    if(result.status===200){smsPolicy=result.json;watch();}
    return smsPolicy;
   }).catch(()=>smsPolicy).finally(()=>{smsPolicyRequest=null;});
   return smsPolicyRequest;
  };
  function projectSubmissionSms(submit){
   if(!smsPolicy?.requireSubmissionPhone){smsFields?.remove();return;}
   if(!smsFields){
    smsFields=document.createElement('div');
    smsFields.className='contact-fields';
    smsFields.innerHTML='<label>手机号<input type="tel" inputmode="tel" autocomplete="tel-national" maxlength="11"></label><label>短信验证码<input type="text" inputmode="numeric" autocomplete="one-time-code" maxlength="6"></label><button type="button" class="btn secondary">获取验证码</button><p role="status" aria-live="polite"></p>';
    const [phone,code]=smsFields.querySelectorAll('input');
    const send=smsFields.querySelector('button'),feedback=smsFields.querySelector('p');
    send.addEventListener('click',async e=>{
     e.preventDefault();e.stopPropagation();
     if(smsSending||Date.now()<smsNextSend)return;
     const number=phone.value.trim();
     if(!/^1[3-9][0-9]{9}$/.test(number)){feedback.textContent='请输入有效的手机号。';phone.focus();return;}
     smsSending=true;send.disabled=true;feedback.textContent='正在发送验证码…';
     try{
      const result=await get('/nhww/api/public/sms/send',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({phone:number})});
      if(result.status!==200||result.json.ok!==true){
       feedback.textContent=result.json.error||'验证码暂未发送，请稍后再试。';return;
      }
      smsNextSend=Date.now()+60000;code.value='';code.focus();feedback.textContent='验证码已发送，5分钟内有效。';
      setTimeout(()=>{if(!smsSending)send.disabled=false;},60000);
     }catch{feedback.textContent='暂时无法发送验证码，请稍后再试。';}
     finally{smsSending=false;send.disabled=Date.now()<smsNextSend;}
    });
   }
   if(!smsFields.isConnected)(submit.parentElement||submit).before(smsFields);
  }
"""
updated = replace_once(before, '  function watch(){', support+'  function watch(){')
updated = replace_once(updated, '   if(submit){submit.disabled=submitting;showSubmit(submitMessage);}', '''   if(submit){
    if(!smsPolicy&&!smsPolicyRequest)void syncSmsPolicy();
    projectSubmissionSms(submit);
    submit.disabled=submitting;showSubmit(submitMessage);
   }''')
updated = replace_once(updated, """     const res=await get('/nhww/api/cases',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({situation})});""", """     const policy=await syncSmsPolicy();
     const payload={situation};
     if(policy?.requireSubmissionPhone){
      const [phone,code]=smsFields?.querySelectorAll('input')||[];
      payload.phone=phone?.value.trim()||'';payload.code=code?.value.trim()||'';
      if(!/^1[3-9][0-9]{9}$/.test(payload.phone)||!/^\\d{6}$/.test(payload.code)){
       showSubmit('请填写有效手机号和六位短信验证码。');
       (!/^1[3-9][0-9]{9}$/.test(payload.phone)?phone:code)?.focus();return true;
      }
     }
     const res=await get('/nhww/api/cases',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(payload)});""")
updated = replace_once(updated, """     }else showSubmit('暂时无法提交，已保留填写内容，请稍后重试。');""", """     }else showSubmit(policy?.requireSubmissionPhone&&res.status<500&&res.json.error||'暂时无法提交，已保留填写内容，请稍后重试。');""")
raw = updated.encode()
version = hashlib.sha256(raw).hexdigest()[:16]
changes = {js: raw}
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
    for asset,expected in [('parent.html',version.encode()),('live-scheme1.js?v=NHWW-'+version,b'projectSubmissionSms')]:
        with urllib.request.urlopen(urllib.request.Request(base+asset,headers={'Cache-Control':'no-cache'}),timeout=8) as response:
            if expected not in response.read():
                raise RuntimeError('PARENT_SMS_READBACK_FAILED')
except Exception:
    for file,data in saved.items():
        write(file,data)
    raise
print('Parent SMS form code deployed: '+version)
PY
