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
helper = """function canMoveNextNode(nodes, source, target){
 if(target===0||target===source||!nodes[target])return false;
 if(nodes[target].flowExecution==='终审发布并抄送')return nodes[source].next===target;
 return nodes.every((node,index)=>node.next===(index<nodes.length-1?index+1:null));
}
function isNextNodeChoice(nodes,source,target){
 return canConnectFlowNode(nodes,source,target)||canMoveNextNode(nodes,source,target);
}
"""
marker='function defaultNextField(nodes){'
assert source.count(marker)==1
source=source.replace(marker,helper+marker,1)
source=source.replace('&&canConnectFlowNode(nodes,selectedNode,index)', '&&isNextNodeChoice(nodes,selectedNode,index)')
source=source.replace('!canConnectFlowNode(nodes,selectedNode,target)', '!isNextNodeChoice(nodes,selectedNode,target)')
old_assignment=' node.next=target;'
assert source.count(old_assignment)==1
source=source.replace(old_assignment,""" let destination=target;
 if(canMoveNextNode(nodes,selectedNode,target)&&node.next!==target){
  const before=nodes.slice();
  const moved=nodes.splice(target,1)[0];
  selectedNode=nodes.indexOf(node);
  destination=selectedNode+1;
  nodes.splice(destination,0,moved);
  nodes.forEach((item,index)=>{
   item.next=index<nodes.length-1?index+1:null;
   for(const route of Object.values(item.replyRoutes||{})){
    if(route.next===undefined)continue;
    const indexAfterMove=nodes.indexOf(before[route.next]);
    if(indexAfterMove>index)route.next=indexAfterMove;
    else {delete route.next;delete route.advance;}
   }
  });
 }else{
  node.next=target;
 }""",1)
source=source.replace("'+(target+1)+' 节点。点击「保存节点」保存。'", "'+(destination+1)+' 节点。点击「保存节点」保存。'")
render_start=source.index(" return '<fieldset id=\"flow-next\"")
render_end=source.index('\n}\nfunction configureNextNode',render_start)
source=source[:render_start]+""" const currentAction=nextAction(linked);
 const options=choices.map(([value,label])=>{
  const available=nodes.some((candidate,index)=>nextAction(candidate)===value&&isNextNodeChoice(nodes,selectedNode,index));
  return '<option value="'+value+'" '+(currentAction===value?'selected':'')+' '+(available||currentAction===value?'':'disabled')+'>'+label+(available||currentAction===value?'':'（暂无可选节点）')+'</option>';
 }).join('');
 const alternatives=nodes.map((candidate,index)=>nextAction(candidate)===currentAction&&isNextNodeChoice(nodes,selectedNode,index)?index:null).filter(index=>index!==null);
 const targets=alternatives.length>1?'<div class="actions">'+alternatives.map(index=>'<button type="button" class="button" data-next-target="'+index+'" aria-pressed="'+(node.next===index)+'">第 '+(index+1)+' 节点 · '+flowEscape(flowDutyName(nodes[index]))+'</button>').join('')+'</div>':'';
 return '<label class="field"><span>下一节点</span><select id="flow-next" data-next-action aria-label="下一节点"><option value="" disabled '+(!currentAction?'selected':'')+'>请选择下一节点</option>'+options+'</select></label><p class="metadata flow-next-destination">'+destination+'</p>'+targets;"""+source[render_end:]
source = re.sub(r"  status.textContent='没有可连接的[^\n]+", "  status.textContent='这次选择未生效，原连接已保留。';", source, count=1)
source = source.replace("return '<label class=\"check\" style=\"display:flex;align-items:center;gap:10px;min-height:44px;margin:0;padding:0;cursor:pointer\">", "return '<label class=\"check\" style=\"display:flex;align-items:center;gap:10px;min-height:44px;margin:0;padding:0;cursor:pointer\">")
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
