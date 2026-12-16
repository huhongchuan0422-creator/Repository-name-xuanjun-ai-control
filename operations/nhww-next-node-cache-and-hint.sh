#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import hashlib, os, re, subprocess, tempfile
from pathlib import Path
from urllib.request import urlopen
root = Path('/opt/nhww/current/public').resolve(strict=True)
script = root / 'authority-interactions.js'
before = script.read_bytes()
source = before.decode('utf-8')
def replace_once(old,new):
    global source
    assert source.count(old)==1, 'Unexpected source: '+old[:70]
    source=source.replace(old,new,1)
replace_once('function defaultNextField(nodes){', '''const pendingNextActions=new WeakMap();
function commitPendingNextAction(nodes,node){
 const requested=pendingNextActions.get(node);
 if(!requested)return;
 const rule=schoolExecutions[requested];
 const oldNodes=nodes.slice();
 const links=new Map(oldNodes.map(row=>[row,oldNodes[row.next]]));
 const final=requested==='终审发布并抄送';
 let target=final?nodes.find(row=>row!==node&&nextAction(row)===requested):undefined;
 if(target){
  const previous=oldNodes.find(row=>links.get(row)===target);
  if(previous)links.delete(previous);
  nodes.splice(nodes.indexOf(target),1);
 }else{
  target={type:rule.type,flowExecution:requested,mode:'单人办理',dept:'全部部门',job:'全部合资格岗位',people:[],next:null};
 }
 if(rule.type==='回复'&&!oldNodes.includes(target))target.replyActions={reply:rule.reply,transfer:!rule.reply};
 if(final)links.delete(target);
 else links.set(target,links.get(node));
 links.set(node,target);
 nodes.splice(nodes.indexOf(node)+1,0,target);
 for(const row of nodes){
  const destination=nodes.indexOf(links.get(row));
  row.next=destination>=0?destination:null;
  for(const route of Object.values(row.replyRoutes||{})){
   if(route.next===undefined)continue;
   const next=nodes.indexOf(oldNodes[route.next]);
   if(next>nodes.indexOf(row))route.next=next;
   else {delete route.next;delete route.advance;}
  }
 }
 selectedNode=nodes.indexOf(node);
 pendingNextActions.delete(node);
}
window.addEventListener('click',event=>{
 const button=event.target.closest?.('[data-act="save-node"],[data-act="enable-flow"],[data-act="delta-save-leave"]');
 if(page.id!=='P21'||!button)return;
 const nodes=flowNodes();
 const node=nodes[selectedNode];
 if(pendingNextActions.has(node)){
  commitPendingNextAction(nodes,node);
  setTimeout(()=>{if(page.id==='P21')paintFlow()},0);
 }
},true);
function defaultNextField(nodes){''')
replace_once(' const currentAction=nextAction(linked);',' const currentAction=pendingNextActions.get(node)||nextAction(linked);')
start=source.index(' const options=choices.map',source.index('function defaultNextField'))
end=source.index(' const alternatives=',start)
source=source[:start]+''' const options=choices.map(([value,label])=>'<option value="'+value+'" '+(currentAction===value?'selected':'')+'>'+label+'</option>').join('');
'''+source[end:]
replace_once(' if(explicitTarget===undefined&&nextAction(nodes[node.next])===execution)return;', ''' pendingNextActions.delete(node);
 if(explicitTarget===undefined&&nextAction(nodes[node.next])===execution){paintFlow();return;}''')
start=source.index(" if(target===undefined||!isNextNodeChoice",source.index('function configureNextNode'))
end=source.index(' let destination=target;',start)
source=source[:start]+''' if(target===undefined||!isNextNodeChoice(nodes,selectedNode,target)){
  pendingNextActions.set(node,execution);
  deltaDirty=true;
  paintFlow();
  const status=document.querySelector('#flow-save-status');
  status.hidden=false;
  status.textContent=execution==='终审发布并抄送'
   ?'保存后接入终审，终审后结束。原有节点仍保留，请核对流程顺序。'
   :'保存后新增所选节点，请为新节点配置办理人员。';
  return;
 }
'''+source[end:]
after = source.encode()
assert b'<select id="flow-next" data-next-action' in after
tag = hashlib.sha256(after).hexdigest()[:16].encode()
pattern = rb'(src="authority-interactions\.js)(?:\?[^"]*)?"'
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
        assert b'authority-interactions.js?v=NHWW-'+tag in r.read()
    with urlopen(base+'authority-interactions.js?v=NHWW-'+tag.decode(),timeout=15) as r:
        assert r.read()==after
except Exception:
    for path in reversed(applied):
        write(path,edits[path][0])
    raise
print('NHWW_LAYOUT_CACHE_AND_HINT_OK',tag.decode(),len(edits),backup)
PY
