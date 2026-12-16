import {moveCut,slots,addCut,deleteCut,remapMaterials} from './timeline.mjs';
let project,manifest,materials,currentOutput,stopAt=null;
const $=s=>document.querySelector(s), video=$('#output');
async function get(url){const r=await fetch(url);if(!r.ok)throw new Error(await r.text());return r.json();}
async function post(url,value){const r=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(value)});const v=await r.json();if(!r.ok)throw new Error(v.error||r.status);return v;}
function setOutput(output){currentOutput=output;$('#download').hidden=false;$('#play').disabled=false;$('#preview-info').textContent='已保存的成片可預覽與下載。';video.src=output.url;$('#output-sha').textContent=output.sha256;$('#download').href=output.url.startsWith('/outputs/')?output.url+'?download=1':'/download/baseline.mp4';window.BCurrentOutput=output;}
function draw(){
 $('#revision').textContent='已读模板 revision '+project.timeline.revision;
 $('#source-mode').textContent=project.sourceInfo.mode;
 $('#source-share').value=project.sourceInfo.shareTextOriginal;
 $('#cuts').replaceChildren();
 for(const [index,c] of project.timeline.cuts.entries()){const label=document.createElement('label');label.textContent='切點 '+(index+1)+(c.origin==='manual'?'（手動編排）':'（自動）')+' 秒 ';
 const input=document.createElement('input');input.id=c.id;input.type='number';input.step='0.04';input.value=c.us/1e6;
 input.addEventListener('change',()=>{try{project.timeline=moveCut(project.timeline,c.id,Math.round(Number(input.value)*1e6));$('#error').textContent='';draw();}catch(e){$('#error').textContent=e.message;input.value=c.us/1e6;}});
 const del=document.createElement('button');del.textContent='刪除此切點';del.dataset.deleteCut=c.id;del.onclick=()=>editTimeline(deleteCut(project.timeline,c.id));label.append(input,del);$('#cuts').append(label);}
 $('#slots').replaceChildren();
 for(const [i,s] of slots(project.timeline).entries()){
  const tr=document.createElement('article');tr.className='shot-card';tr.dataset.slot=s.id;
  tr.innerHTML='<img alt="鏡頭 '+(i+1)+' 所選素材縮圖" src="/thumbs/'+s.id+'.jpg"><div class="shot-heading"><strong>鏡頭 '+(i+1)+'</strong><span class="duration">'+(s.durationUs/1e6)+' 秒</span></div><p class="shot-time">'+(s.inUs/1e6)+' — '+(s.outUs/1e6)+' 秒</p><div class="slot-material"></div><div class="slot-preview"></div>';
  const select=document.createElement('select');select.id='material-'+(i+1);select.setAttribute('aria-label','鏡頭 '+(i+1)+' 替換素材');
  for(const m of materials){const o=document.createElement('option');o.value=m.id;o.textContent=m.label||m.id;select.append(o);}select.value=project.materialsBySlot[i];select.onchange=()=>project.materialsBySlot[i]=select.value;tr.querySelector('.slot-material').append(select);
  const play=document.createElement('button');play.className='secondary';play.textContent='點播素材';play.onclick=()=>{const m=materials.find(x=>x.id===project.materialsBySlot[i]);if(m?.kind==='uploaded-file'){video.src='/media/material/'+m.fileName;video.currentTime=m.inUs/1e6;stopAt=(m.inUs+s.durationUs)/1e6;}else{if(['/Clip_presentazione.webm','/WEB_Clip.webm','/Felix_Nartey_-_clip.webm'].some(x=>(project.sourceInfo.playbackUrl||'').includes(x))){$('#error').textContent='原來源受限，請先選擇本機有權素材';return;}video.src=project.sourceInfo.playbackUrl||'/media/reference.mp4';video.currentTime=(s.inUs+(project.sourceInfo.sourceOffsetUs||0))/1e6;stopAt=s.outUs/1e6;}video.play().catch(e=>$('#error').textContent=e.message);};tr.querySelector('.slot-preview').append(play);$('#slots').append(tr);
 }
 $('#project-summary').textContent=slots(project.timeline).length+' 個鏡頭 · '+(project.timeline.endUs/1e6)+' 秒';
 window.BLoadedProject=structuredClone(project);
}
video.addEventListener('timeupdate',()=>{if(stopAt!==null&&video.currentTime>=stopAt){video.pause();stopAt=null;}});
$('#play').onclick=async()=>{try{stopAt=null;if(!video.src.endsWith(currentOutput.url))video.src=currentOutput.url;video.currentTime=0;video.playbackRate=1;window.BPlaybackStarted=performance.now();window.BPlaybackProof=null;$('#playback').textContent='播放中';await video.play();}catch(e){$('#error').textContent=e.message;}};
video.addEventListener('ended',()=>{const q=video.getVideoPlaybackQuality();const proof={ended:video.ended,currentTime:video.currentTime,duration:video.duration,rate:video.playbackRate,elapsedMs:performance.now()-window.BPlaybackStarted,frames:q.totalVideoFrames,outputSha256:currentOutput.sha256};window.BPlaybackProof=proof;$('#playback').textContent=JSON.stringify(proof);});
$('#save').onclick=async()=>{try{project.sourceInfo.shareTextOriginal=$('#source-share').value;const stored=await get('/api/project');if(JSON.stringify(project)===JSON.stringify(stored)){$('#save-status').textContent='項目已保存，沒有修改；成片保持不變。';window.BSameSavedProjectAcknowledged=true;return;}project=await post('/api/project',project);draw();clearOutput('模板修改已保存，請合成新預覽。');$('#save-status').textContent='已持久保存 revision '+project.timeline.revision;$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}};
$('#render').onclick=async()=>{const button=$('#render');button.disabled=true;try{const proof=await post('/api/render',{revision:project.timeline.revision});setOutput(proof.output);window.BRenderReceipt=proof;$('#receipt').textContent=JSON.stringify(proof,null,2);$('#render-status').textContent='合成已完成，可預覽與下載。';$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}finally{button.disabled=false;}};
try{const values=await Promise.all([get('/api/project'),get('/api/manifest'),get('/api/materials'),get('/api/current-output')]);[project,manifest,materials]=values;if(values[3]){setOutput(values[3].output);$('#receipt').textContent=JSON.stringify(values[3],null,2);window.BRestoredOutput=values[3];$('#render-status').textContent='已讀回此項目的保存成片。';}else clearOutput('尚無此版本成片，請選擇用途並合成預覽。');if(project)draw();window.BReady=true;}catch(e){$('#error').textContent=e.message;}
function clearOutput(message){$('#output-sha').textContent='';$('#receipt').textContent='';$('#playback').textContent='';currentOutput=null;window.BCurrentOutput=null;video.removeAttribute('src');$('#download').hidden=true;$('#play').disabled=true;$('#preview-info').textContent=message;}


$('#upload-detect').onclick=async()=>{try{const file=$('#reference-file').files[0];if(!file)throw new Error('请选择原片');$('#upload-status').textContent='自动检测中';const r=await fetch('/api/upload-reference'+($('#flash-option')?.checked?'?flash=1':''),{method:'POST',headers:{'Content-Type':'video/mp4'},body:file});const v=await r.json();if(!r.ok)throw new Error(v.error);project=v.project;materials=v.materials;window.BDetection=v.detection;draw();$('#upload-status').textContent='自动检测已冻结 '+v.detection.observedCutsUs.length+' 个切点';}catch(e){$('#error').textContent=e.message;}};

window.addEventListener('B-project-loaded',e=>{project=e.detail.project;materials=e.detail.materials;draw();});

window.addEventListener('B-output-selected',e=>setOutput(e.detail));

function editTimeline(next){project.materialsBySlot=remapMaterials(project.timeline,next,project.materialsBySlot);project.timeline=next;draw();}
$('#add-cut').onclick=()=>{try{editTimeline(addCut(project.timeline,Math.round(Number($('#new-cut-seconds').value)*1e6)));$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}};
$('#vfx-review').onclick=async()=>{try{const r=await post('/api/vfx-suggestions',{revision:project.timeline.revision});window.BVfxSuggestions=r;$('#vfx-suggestions').replaceChildren();for(const row of r.rows.filter(x=>x.advisory==='LIKELY_SAME_SHOT_VFX_RAMP')){const b=document.createElement('button');b.textContent='建議同鏡光效 '+row.rawMediaPts+' 秒：明確採納移除此點';b.dataset.vfxFrame=row.frame;b.onclick=()=>{const us=r.framePtsUs[row.frame],c=project.timeline.cuts.find(c=>c.detectedUs===us);if(c){editTimeline(deleteCut(project.timeline,c.id));window.BVfxAdopted={frame:row.frame,us};}};$('#vfx-suggestions').append(b);}}catch(e){$('#error').textContent=e.message;}};

$('#export-source').onclick=async()=>{try{const proof=await post('/api/export-source',{revision:project.timeline.revision});setOutput(proof.output);window.BSourceExportReceipt=proof;$('#receipt').textContent=JSON.stringify(proof,null,2);$('#render-status').textContent='來源匯出已完成，署名與許可保留。';$('#error').textContent='';}catch(e){$('#error').textContent=e.message;}};

$('#upload-materials').onclick=async()=>{try{const files=[...$('#replacement-files').files];if(!files.length)throw Error('請選擇有權使用的本機素材');const uploaded=[];for(const file of files){const r=await fetch('/api/upload-material?name='+encodeURIComponent(file.name),{method:'POST',headers:{'Content-Type':'video/mp4'},body:file});const v=await r.json();if(!r.ok)throw Error(v.error);uploaded.push(v.material);materials=v.materials;}draw();window.BMaterialUploadReceipt=uploaded;$('#materials-upload-status').textContent='已加入 '+uploaded.length+' 個檔案；請逐槽明確選擇後保存，再合成匯出。畫面用所選素材，音軌沿自有基線；不是原來源重剪。';}catch(e){$('#error').textContent=e.message;}};
