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
start=source.index('function projectAdministratorActions(c)')
end=source.index('function projectArchiveButton(c)',start)
panel=source[start:end]
def change(old,new):
    global panel
    assert panel.count(old)==1,'Unexpected administrator action markup'
    panel=panel.replace(old,new,1)
change('const [cancel,save]=host.querySelectorAll', '''const formStatus=document.createElement('p');
   formStatus.className='notice';
   formStatus.setAttribute('role','status');
   formStatus.hidden=true;
   host.querySelector('.actions').before(formStatus);
   const feedback=(message,popup=true)=>{
    formStatus.hidden=false;
    formStatus.textContent=message;
    if(popup)window.alert(message);
   };
   const [cancel,save]=host.querySelectorAll''')
change("""    if(!reason||!to.value||assign&&mode.value!=='单人办理'&&!second.value||!assign&&!from.value){
     status.textContent='请选择办理人员并填写处理原因。';return;
    }""","""    if(!to.value){feedback('请选择接手人。');to.focus();return;}
    if(from&&!from.value){feedback('请选择原办理人。');from.focus();return;}
    if(second&&mode.value!=='单人办理'&&!second.value){
     feedback('「'+mode.value+'」需要选择第二名回复人员。只有一位接手人时，请选「单人办理」。');
     second.focus();
     return;
    }
    if(!reason){feedback('请填写处理原因。');host.querySelector('textarea').focus();return;}
    feedback(assign?'正在交办…':'正在转办…',false);""")
change("""     host.replaceChildren();
     status.textContent=assign?'已交办。':'已转办。';
     location.reload();
    }catch(error){status.textContent=error.message;}""","""     feedback(assign?'交办成功。':'转办成功。');
     noteActiveCase(c.id);
     const detail=location.pathname+location.search+E.hash('P05','只读',{ncase:c.id});
     if(location.href===new URL(detail,location.href).href)location.reload();
     else {location.replace(detail);location.reload();}
    }catch(error){feedback((assign?'交办失败。':'转办失败。')+error.message);}""")
change('  }catch(error){status.textContent=error.message;}',"""  }catch(error){status.textContent=error.message;window.alert(error.message);}""")
source=source[:start]+panel+source[end:]
after = source.encode()
assert b'const formStatus=document.createElement' in after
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
print('NHWW_ADMIN_ASSIGN_FEEDBACK_OK',tag.decode(),len(edits),backup)
PY
