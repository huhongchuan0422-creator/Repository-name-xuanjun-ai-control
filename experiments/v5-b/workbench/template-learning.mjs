// V5-B: Offline learning from explicit shot metadata; no video upload or model call.
const clean = v => typeof v === 'string' && v.trim() && !/^(不适用|未知|unknown|n\/a)/i.test(v.trim()) ? v.trim() : null;
const fixed = (n, fps) => Math.round(n * fps);
const second = (n, fps) => Math.round(n / fps * 1e6) / 1e6;
const fmt = (n, fps) => Number(second(n,fps).toFixed(3)) + ' 秒';
const fail = (message) => {throw Error(message)};
const editable = {requiredShotScale:'景别',composition:'构图',transition:'转场'};
function index(t) {
  if (!clean(t?.version) || !Number.isFinite(t.fps) || t.fps<=0 || !Array.isArray(t.slots) || !t.slots.length) fail('INVALID_TEMPLATE');
  const map = new Map();
  for (const s of t.slots) {
    if (!(Number.isSafeInteger(s.slot)&&s.slot>0||typeof s.slot==='string'&&s.slot.trim()) || map.has(String(s.slot)) || !Number.isFinite(s.seconds) || fixed(s.seconds,t.fps)<1) fail('INVALID_SLOT');
    map.set(String(s.slot),s);
  }
  return map;
}
export function compareShots(target, reference, pairs) {
  const a=index(target), b=index(reference), fps=target.fps;
  if (!Array.isArray(pairs) || !pairs.length) fail('SHOT_PAIRS_REQUIRED');
  const edits=[], matches=[], seen=new Set(), lastTarget=[...a.keys()].at(-1);
  for (const p of pairs) {
    const key=String(p.target), s=a.get(key), r=b.get(String(p.reference));
    if(!s||!r||seen.has(key))fail('INVALID_SHOT_PAIR');seen.add(key);
    const lo=fixed(s.seconds,fps), hi=fixed(r.seconds,fps);
    if (hi===lo){
      matches.push({slot:s.slot,referenceSlot:r.slot,label:'时长一致：'+fmt(lo,fps)});
    } else if (hi>0) {
      edits.push({id:JSON.stringify([s.slot,'seconds']),slot:s.slot,referenceSlot:r.slot,field:'seconds',before:s.seconds,after:second(hi,fps),label:'时长 '+fmt(lo,fps)+' → '+fmt(hi,fps)});
    }
    for(const [field,title] of Object.entries(editable)){
      const before=clean(s[field]), after=clean(r[field]);
      if(!after)continue;
      if(before===after) continue;
      if(field==='transition' && key===lastTarget)continue;
      edits.push({id:JSON.stringify([s.slot,field]),slot:s.slot,referenceSlot:r.slot,field,before:s[field]??null,after,label:title+'：'+(before??'未标')+' → '+after});
    }
  }
  return {parentVersion:target.version,referenceVersion:reference.version,matches,edits};
}
export function saveLearnedVersion(parent, reference, pairs, {selectedIds,newVersion}) {
  const map=index(parent), review=compareShots(parent,reference,pairs);
  if (!clean(newVersion) || newVersion===parent.version)fail('NEW_VERSION_REQUIRED');
  if(!Array.isArray(selectedIds)||!selectedIds.length||new Set(selectedIds).size!==selectedIds.length)fail('SELECT_VALID_EDITS');
  const pool=new Map(review.edits.map(x=>[x.id,x]));
  if(selectedIds.some(id=>!pool.has(id)))fail('UNKNOWN_EDIT');
  const child=structuredClone(parent), fps=parent.fps, bySlot=index(child);
  child.version=newVersion; child.parentVersion=parent.version;
  const changedSlots=new Set();
  const changes=selectedIds.map(id=>{
    const change=pool.get(id), key=String(change.slot), dest=bySlot.get(key);dest[change.field]=change.after;
    if(change.field==='seconds' || change.field==='requiredShotScale' || change.field==='composition')changedSlots.add(key);
    return change;
  });
  let offset=0;
  for(const s of child.slots){
    const span=fixed(s.seconds,fps);
    s.targetIn=second(offset,fps);offset+=span;s.targetOut=second(offset,fps);
    if(changedSlots.has(String(s.slot)) && (s.replacementSource!=null || s.replacementIn!=null || s.replacementOut!=null)){
      s.previousReplacement={source:map.get(String(s.slot)).replacementSource??null,in:map.get(String(s.slot)).replacementIn??null,out:map.get(String(s.slot)).replacementOut??null};
      delete s.replacementSource;delete s.replacementIn;delete s.replacementOut;
    }
  }
  child.timelineDuration=second(offset,fps);child.learning={referenceVersion:reference.version,changes};
  return child;
}

