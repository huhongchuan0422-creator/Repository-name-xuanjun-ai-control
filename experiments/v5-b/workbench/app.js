import {moveCut,slots,addCut,deleteCut,remapMaterials} from './timeline.mjs';
let project,manifest,materials,currentOutput,stopAt=null;
const $=s=>document.querySelector(s), video=$('#output');
async function get(url){const r=await fetch(url);if(!r.ok)throw new Error(await r.text());return r.json();}
async function post(url,value){const r=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(value)});const v=await r.json();if(!r.ok)throw new Error(v.error||r.status);return v;}
function setOutput(output){currentOutput=output;video.src=output.url;$('#output-sha').textContent=output.sha256;$('#download').href=output.url.startsWith('/outputs/')?output.url+'?download=1':'/download/baseline.mp4';window.BCurrentOutput=output;}
function draw(){
 $('#revision').textContent='已读模板 revision '+project.timeline.revision;
 $('#source-mode').textContent=project.sourceInfo.mode;
 $('#share-text').value=project.sourceInfo.shareTextOriginal;
 $('#cuts').replaceChildren();
 for(const [index,c] of project.timeline.cuts.entries()){const label=document.createElement('label');label.textContent='切點 '+(index+1)+(c.origin==='manual'?'（手動編排）':'（自動）')+' 秒 ';
 const input=document.createElement('input');input.id=c.id;input.type='number';input.step='0.04';input.value=c.us/1e6;
 input.addEventListener('change',()=>{try{project.timeline=moveCut(project.timeline,c.id,Math.round(Number(input.value)*1e6));$('#error').textContent='';draw();}catch(e){$('#error').textContent=e.message;input.value=c.us/1e6;}});
 const del=document.createElement('button');del.textContent='刪除此切點';del.dataset.deleteCut=c.id;del.onclick=()=>editTimeline(deleteCut(project.timeline,c.id));label.append(input,del);$('#cuts').append(label);}
 $('#slots').replaceChildren();
 for(const [i,s] of slots(project.timeline).entries()){const tr=document.createElement('tr');tr.dataset.slot=s.id;tr.innerHTML='<td><img alt="槽位缩略图" src="/thumbs/'+s.id+'.jpg"></td><td>'+s.id+'</td><td>'+(s.inUs/1e6)+' / '+(s.outUs/1e6)+'</td><td class="duration">'+(s.durationUs/1e6)+'</td><td></td><td></td>';
 const select=document.createElement('select');select.id='material-'+(i+1);
 for(const m of materials){const o=document.createElement('option');o.value=m.id;o.textContent=(m.label||m.id)+' · '+((m.outUs-m.inUs)/1e6)+'秒';select.append(o);}
 select.value=project.materialsBySlot[i];select.onchange=()=>project.materialsBySlot[i]=select.value;tr.children[4].append(select);
 const play=document.createElement('button');play.textContent='點播所選素材';play.onclick=()=>{const m=materials.find(x=>x.id===project.materialsBySlot[i]);if(m?.kind==='uploaded-file'){video.src='/media/material/'+m.fileName;video.currentTime=m.inUs/1e6;stopAt=(m.inUs+s.durationUs)/1e6;}else{if((project.sourceInfo.playbackUrl||'').includes('/Clip_presentazione.webm')||(project.sourceInfo.playbackUrl||'').includes('/WEB_Clip.webm')||(project.sourceInfo.playbackUrl||'').includes('/Felix_Nartey_-_clip.webm')){$('#error').textContent='原來源受限，請先明確選擇本機有權素材再點播';return;}video.src=project.sourceInfo.playbackUrl||'/media/reference.mp4';video.currentTime=(s.inUs+(project.sourceInfo.sourceOffsetUs||0))/1e6;stopAt=s.outUs/1e6;}video.play().catch(e=>$('#error').textContent=e.message);};tr.children[5].append(play);$('#slots').append(tr);}
 window.BLoadedProject=structuredClone(project);
}
video.addEventListener('timeupdate',()=>{if(stopAt!==null&&video.currentTime>=stopAt){video.pause();stopAt=null;}});
$('#play').onclick=async()=>{try{stopAt=null;if(!video.src.endsWith(currentOutput.url))video.src=currentOutput.url;video.currentTime=0;video.playbackRate=1;window.BPlaybackStarted=performance.now();window.BPlaybackProof=null;$('#playback').textContent='播放中';await video.play();}catch(e){$('#error').textContent=e.message;}};
video.addEventListener('ended',()=>{const q=video.getVideoPlaybackQuality();const proof={ended:video.ended,currentTime:video.currentTime,duration:video.duration,rate:video.playbackRate,elapsedMs:performance.now()-window.BPlaybackStarted,frames:q.totalVideoFrames,outputSha256:currentOutput.sha256};window.BPlaybackProof=proof;$('#playback').textContent=JSON.stringify(proof);});
$('#save').onclick=async()=>{try{project.sourceInfo.shareTextOriginal=$('#share-text').value;project=await post('/api/project',project);draw();$('#save-status').textContent='已持久保存 revision '+project.timeline.revision;$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}};
$('#render').onclick=async()=>{const button=$('#render');button.disabled=true;try{const proof=await post('/api/render',{revision:project.timeline.revision});setOutput(proof.output);window.BRenderReceipt=proof;$('#receipt').textContent=JSON.stringify(proof,null,2);$('#render-status').textContent='渲染完成 · revision '+proof.projectRevision;$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}finally{button.disabled=false;}};
try{[project,manifest,materials]=await Promise.all([get('/api/project'),get('/api/manifest'),get('/api/materials')]);setOutput({url:'/media/baseline.mp4',...manifest.baseline});if(project)draw();window.BReady=true;}catch(e){$('#error').textContent=e.message;}

$('#upload-detect').onclick=async()=>{try{const file=$('#reference-file').files[0];if(!file)throw new Error('请选择原片');$('#upload-status').textContent='自动检测中';const r=await fetch('/api/upload-reference'+($('#flash-option')?.checked?'?flash=1':''),{method:'POST',headers:{'Content-Type':'video/mp4'},body:file});const v=await r.json();if(!r.ok)throw new Error(v.error);project=v.project;materials=v.materials;window.BDetection=v.detection;draw();$('#upload-status').textContent='自动检测已冻结 '+v.detection.observedCutsUs.length+' 个切点';}catch(e){$('#error').textContent=e.message;}};

window.addEventListener('B-project-loaded',e=>{project=e.detail.project;materials=e.detail.materials;draw();});

window.addEventListener('B-output-selected',e=>setOutput(e.detail));

function editTimeline(next){project.materialsBySlot=remapMaterials(project.timeline,next,project.materialsBySlot);project.timeline=next;draw();}
$('#add-cut').onclick=()=>{try{editTimeline(addCut(project.timeline,Math.round(Number($('#new-cut-seconds').value)*1e6)));$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}};
$('#vfx-review').onclick=async()=>{try{const r=await post('/api/vfx-suggestions',{revision:project.timeline.revision});window.BVfxSuggestions=r;$('#vfx-suggestions').replaceChildren();for(const row of r.rows.filter(x=>x.advisory==='LIKELY_SAME_SHOT_VFX_RAMP')){const b=document.createElement('button');b.textContent='建議同鏡光效 '+row.rawMediaPts+' 秒：明確採納移除此點';b.dataset.vfxFrame=row.frame;b.onclick=()=>{const us=r.framePtsUs[row.frame],c=project.timeline.cuts.find(c=>c.detectedUs===us);if(c){editTimeline(deleteCut(project.timeline,c.id));window.BVfxAdopted={frame:row.frame,us};}};$('#vfx-suggestions').append(b);}}catch(e){$('#error').textContent=e.message;}};

$('#export-source').onclick=async()=>{try{const proof=await post('/api/export-source',{revision:project.timeline.revision});setOutput(proof.output);window.BSourceExportReceipt=proof;$('#receipt').textContent=JSON.stringify(proof,null,2);$('#render-status').textContent='已匯出所選來源；署名與同許可已寫入';$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}};

$('#upload-materials').onclick=async()=>{try{const files=[...$('#replacement-files').files];if(!files.length)throw Error('請選擇有權使用的本機素材');const uploaded=[];for(const file of files){const r=await fetch('/api/upload-material?name='+encodeURIComponent(file.name),{method:'POST',headers:{'Content-Type':'video/mp4'},body:file});const v=await r.json();if(!r.ok)throw Error(v.error);uploaded.push(v.material);materials=v.materials;}draw();window.BMaterialUploadReceipt=uploaded;$('#materials-upload-status').textContent='已加入 '+uploaded.length+' 個檔案；請逐槽明確選擇後保存，再合成匯出。畫面用所選素材，音軌沿自有基線；不是原來源重剪。';}catch(e){$('#error').textContent=e.message;}};
