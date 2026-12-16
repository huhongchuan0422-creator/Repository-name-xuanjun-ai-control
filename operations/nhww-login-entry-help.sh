#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import hashlib, os, re, subprocess, tempfile
from pathlib import Path
from urllib.request import urlopen
root = Path('/opt/nhww/current/public').resolve(strict=True)
script = root / 'live-scheme1.js'
before = script.read_bytes()
source = before.decode('utf-8')
def replace(old,new):
    global source
    assert source.count(old)==1, 'Unexpected login markup: '+old[:65]
    source=source.replace(old,new,1)
replace("function gate(message=''){",'''function openPasswordHelp(){
 const dialog=document.createElement('dialog');
 dialog.className='card';
 dialog.style.cssText='width:min(90vw,420px)';
 const teacher=entry==='teacher';
 dialog.innerHTML='<h2>忘记密码</h2><p>'+(teacher
  ?'已关联微信的教职工可以先从微信进入工作台。忘记账号或密码，请联系学校管理员核验身份并处理账号。'
  :'请联系学校的系统负责人核验管理员身份并办理密码恢复。')+'</p><div class="actions"><button type="button">关闭</button></div>';
 if(teacher&&/MicroMessenger/i.test(navigator.userAgent)){
  const link=document.createElement('a');
  link.className='button primary';
  link.href='/nhww/api/staff/wechat/login';
  link.textContent='使用已关联的微信进入';
  dialog.querySelector('.actions').prepend(link);
 }
 dialog.querySelector('button').onclick=()=>dialog.close();
 dialog.addEventListener('close',()=>dialog.remove(),{once:true});
 document.body.append(dialog);
 dialog.showModal();
}
function gate(message=''){''')
replace('<h2>工作台登录</h2><form id="nc1-login">', """<h2>'+(entry==='admin'?'管理员登录':'教职工工作台登录')+'</h2><form id="nc1-login">""")
replace('<span>口令</span><input id="nc1-p"', '<span>密码</span><input id="nc1-p"')
replace('  const r=await get(\\'/nhww/api/login\\'', '''  const submit=f.querySelector('[type=submit]');
  if(submit.disabled)return;
  submit.disabled=true;err.hidden=true;
  try{
   const r=await get('/nhww/api/login\'''')
replace("""  if(r.json.ok)location.reload();
  else{err.textContent=r.status===429?'尝试过多，请稍后再试。':'账号或密码不正确。';err.hidden=false;}""", """   if(r.json.ok){
    if(entry==='admin'&&Number.isInteger(r.json.person)&&r.json.person>=0){
     location.replace('/nhww/teacher.html?api=1');
    }else if(entry==='teacher'&&r.json.person===-1){
     location.replace('/nhww/admin.html?api=1');
    }else location.reload();
    return;
   }
   err.textContent=r.status===429?'尝试过多，请稍后再试。':r.status===401?'账号或密码不正确。':'暂时无法登录，请稍后重试。';
  }catch{err.textContent='暂时无法连接登录服务，请重试。';}
  err.hidden=false;submit.disabled=false;""")
replace(" if(message){const error=document.getElementById('nc1-err');",''' const shortcuts=document.createElement('div');
 shortcuts.className='actions';
 const help=document.createElement('button');
 help.type='button';help.textContent='忘记密码';help.onclick=openPasswordHelp;
 const other=document.createElement('a');
 other.className='button';
 other.href=entry==='admin'?'/nhww/teacher.html?api=1':'/nhww/admin.html?api=1';
 other.textContent=entry==='admin'?'进入教职工工作台':'管理员登录';
 shortcuts.append(help,other);
 document.getElementById('nc1-login').after(shortcuts);
 if(message){const error=document.getElementById('nc1-err');''')
replace('当前登录会话是教师身份。管理人员资料请使用管理员账号登录。','当前账号是教职工账号。可直接进入教职工工作台，管理人员资料请使用管理员账号。')
replace("  dialog.showModal();\n });\n if(entry==='teacher'){",'''  const recover=document.createElement('button');
  recover.type='button';recover.textContent='忘记密码';
  recover.onclick=()=>{dialog.close();openPasswordHelp();};
  dialog.querySelector('.actions').prepend(recover);
  dialog.showModal();
 });
 if(entry==='teacher'){''')
after = source.encode()
assert b'function openPasswordHelp()' in after
tag = hashlib.sha256(after).hexdigest()[:16].encode()
pattern = rb'(src="live-scheme1\.js)(?:\?[^"]*)?"'
edits = {script: (before,after)}
for path in sorted(root.glob('*.html')):
    if path.is_symlink():
        continue
    original = path.read_bytes()
    updated = re.sub(pattern, lambda match: match[1]+b'?v=NHWW-'+tag+b'"', original)
    if updated != original:
        edits[path]=(original,updated)
assert root/'index.html' in edits, 'No public entry update'
def write(path,data):
    info=path.stat()
    fd,temp=tempfile.mkstemp(dir=root,suffix=path.suffix)
    try:
        with os.fdopen(fd,'wb') as f:
            f.write(data)
            os.fchown(f.fileno(),info.st_uid,info.st_gid)
            os.fchmod(f.fileno(),info.st_mode & 0o777)
        if path==script:
            subprocess.run(['node','--check',temp],check=True)
        os.replace(temp,path)
    finally:
        Path(temp).unlink(missing_ok=True)
backup=Path(tempfile.mkdtemp(prefix='nhww-next-node-ui-',dir='/var/tmp'))
for path,(original,_) in edits.items():
    (backup/path.name).write_bytes(original)
applied=[]
try:
    for path,(_,updated) in edits.items():
        write(path,updated)
        applied.append(path)
    base='https://xuanjunai.xin/nhww/'
    with urlopen(base+'?layout='+tag.decode(),timeout=15) as r:
        assert b'live-scheme1.js?v=NHWW-'+tag in r.read()
    with urlopen(base+'live-scheme1.js?v=NHWW-'+tag.decode(),timeout=15) as r:
        assert r.read()==after
except Exception:
    for path in reversed(applied):
        write(path,edits[path][0])
    raise
print('NHWW_LOGIN_ENTRY_HELP_OK',tag.decode(),len(edits),backup)
PY
