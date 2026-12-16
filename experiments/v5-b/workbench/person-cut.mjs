// V5-B isolated person/material adapter; pure, no provider calls or production writes.
const isTime = x => Number.isSafeInteger(x) && x >= 0;
function reject(code, details={}) { return {status:'BLOCKED',code,...details}; }
export function planPersonCut({mode, projectId, template, assets, slots, generationCapability=null}) {
 if (!['reenact-live','replace-animated'].includes(mode)) return reject('MODE_UNSUPPORTED');
 if (typeof projectId!=='string' || !projectId || template?.projectId!==projectId || !Array.isArray(template.shots) || !template.shots.length || !Array.isArray(assets) || !Array.isArray(slots)) return reject('INVALID_INPUT');
 const shots=template.shots, shotIds=new Set(shots.map(s=>s.id));
 if (shotIds.size!==shots.length || shots.some((s,i)=>typeof s.id!=='string'||!s.id||!isTime(s.inMs)||!isTime(s.outMs)||s.outMs<=s.inMs||s.inMs!==(i?shots[i-1].outMs:0))) return reject('TEMPLATE_TIMELINE_INVALID');
 const byId=new Map(assets.map(a=>[a.id,a])), byShot=new Map(slots.map(s=>[s.shotId,s]));
 if (byId.size!==assets.length || byShot.size!==slots.length || slots.some(s=>!shotIds.has(s.shotId))) return reject('DUPLICATE_OR_UNKNOWN_ID');
 const clips=[], unresolved=[];
 const kind=mode==='reenact-live'?'live-footage':'animated-footage';
 for(const shot of shots) {
  const s=byShot.get(shot.id);
  if(!s) {unresolved.push({shotId:shot.id,code:'MISSING_SLOT'}); continue}
  const a=byId.get(s.assetId);
  if(!a || a.projectId!==projectId) {unresolved.push({shotId:shot.id,code:'ASSET_NOT_IN_PROJECT'});continue}
  if(!a.rights?.verified || !a.rights?.ref || !Array.isArray(a.rights.modes) || !a.rights.modes.includes(mode)) {unresolved.push({shotId:shot.id,code:'ASSET_RIGHTS_NOT_VERIFIED'});continue}
  if(s.keepAudio===true && a.rights.audioVerified!==true) {unresolved.push({shotId:shot.id,code:'AUDIO_RIGHTS_NOT_VERIFIED'});continue}
  if(mode==='replace-animated' && a.kind==='character-reference') {
   unresolved.push({shotId:shot.id,code:generationCapability?.verified===true?'GENERATION_REQUIRED':'GENERATION_CAPABILITY_UNVERIFIED',assetId:a.id});continue
  }
  if(a.kind!==kind) {unresolved.push({shotId:shot.id,code:'WRONG_MEDIA_KIND'});continue}
  const len=shot.outMs-shot.inMs;
  if(!isTime(s.trimInMs)||!isTime(a.durationMs)||s.trimInMs+len>a.durationMs) {unresolved.push({shotId:shot.id,code:'ASSET_TOO_SHORT_OR_BAD_TRIM'});continue}
  clips.push({shotId:shot.id,assetId:a.id,sourceInMs:s.trimInMs,sourceOutMs:s.trimInMs+len,startMs:shot.inMs,endMs:shot.outMs,includeAudio:s.keepAudio===true});
 }
 if(unresolved.length) return reject('SLOTS_NOT_READY',{unresolved});
 return {status:'READY_FOR_RENDER',mode,projectId,templateId:template.id,templateVersion:template.version,clips};
}

