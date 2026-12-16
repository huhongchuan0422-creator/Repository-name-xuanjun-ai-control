(function(){'use strict';const modules={};
modules["src/domain.js"]=async function(exports){
'use strict';
// NEW 2026-11-14 support contract for the preserved local modules.
// This is not a recovered historical domain.js or an external service.
const SCHEMA='shiliu.local-reconnect.v1';
const failure=(code,message)=>Object.assign(new Error(message),{code});
const now=()=>new Date().toISOString();
const id=prefix=>prefix+'_'+globalThis.crypto.randomUUID();
function defaultWorkspace(){return {schema:SCHEMA,projects:[],activeProjectId:null,_localRevision:0,lastSavedAt:null};}
function createProject(title,goal){
 if(typeof title!=='string'||!title.trim()||typeof goal!=='string')throw failure('PROJECT_INVALID','请填写项目名称和文字目标，原资料未改动');
 const at=now();return {id:id('project'),title:title.trim(),goal,createdAt:at,updatedAt:at,platforms:[],references:[],scenes:[],assets:[],versions:[],scriptText:'',scriptSnapshots:[],removedScenes:[],knowledge:'',iterations:[],audit:[]};
}
function newScene(number){return {id:id('scene'),number,title:'',duration:'',visual:'',voice:'',assetCodes:[]};}
function validateReferenceLink(text){
 let url;try{url=new URL(text);}catch{throw failure('REFERENCE_LINK_INVALID','作品网址格式无效，未保存');}
 if(!['https:','http:'].includes(url.protocol))throw failure('REFERENCE_LINK_INVALID','请填写 HTTP 或 HTTPS 作品网址；此处只保存文字，不访问网址');
 return url.href;
}
function upgradeWorkspace(value){
 const invalid=()=>{throw failure('LOCAL_WORKSPACE_INVALID','这不是本候选支持的完整工作区格式；未迁移、清空或覆盖原记录');};
 const object=row=>row!==null&&typeof row==='object'&&!Array.isArray(row);
 const text=(row,keys)=>{for(const key of keys)if(typeof row[key]!=='string')invalid();};
 const nullableId=value=>value===null||(typeof value==='string'&&value.length>0);
 const scene=row=>{if(!object(row)||typeof row.id!=='string'||!row.id||!Number.isSafeInteger(row.number)||row.number<1)invalid();text(row,['title','duration','visual','voice']);if(!Array.isArray(row.assetCodes)||row.assetCodes.some(x=>typeof x!=='string'))invalid();};
 const file=row=>{if(!object(row)||typeof row.fileId!=='string'||!row.fileId||!Number.isSafeInteger(row.sizeBytes)||row.sizeBytes<=0)invalid();text(row,['fileName','mimeType']);};
 if(!value||typeof value!=='object'||Array.isArray(value)||value.schema!==SCHEMA||!Array.isArray(value.projects))invalid();
 if(!Number.isSafeInteger(value._localRevision)||value._localRevision<0)invalid();
 const ids=new Set();
 for(const p of value.projects){
  if(!p||typeof p!=='object'||typeof p.id!=='string'||!p.id||ids.has(p.id)||typeof p.title!=='string'||typeof p.goal!=='string'||typeof p.scriptText!=='string'||typeof p.knowledge!=='string')invalid();
  ids.add(p.id);
  for(const key of ['platforms','references','scenes','assets','versions','scriptSnapshots','removedScenes','iterations','audit'])if(!Array.isArray(p[key]))invalid();
  if(p.platforms.some(x=>typeof x!=='string'))invalid();
  const uniqueRows=(rows)=>{const seen=new Set();for(const row of rows){if(!row||typeof row.id!=='string'||!row.id||seen.has(row.id))invalid();seen.add(row.id);}};
  for(const key of ['references','scenes','assets','scriptSnapshots','removedScenes','iterations'])uniqueRows(p[key]);
  for(const s of p.scenes)scene(s);
  for(const a of p.assets){
   if(!object(a)||typeof a.code!=='string'||!a.code||typeof a.title!=='string'||typeof a.requirement!=='string'||!Array.isArray(a.history)||!nullableId(a.fileId))invalid();
   if(a.fileId!==null)file(a);
   for(const previous of a.history){file(previous);text(previous,['at']);}
  }
  for(const r of p.references){
   if(!object(r)||!['link','file'].includes(r.kind))invalid();text(r,['name','note','createdAt','status']);
   if(r.kind==='file')file(r);
   else{if(typeof r.url!=='string'||typeof r.originalText!=='string')invalid();try{validateReferenceLink(r.url);}catch{invalid();}}
  }
  for(const r of p.removedScenes){
   if(!object(r))invalid();scene(r.scene);text(r,['removedAt']);
   if(!Number.isSafeInteger(r.position)||r.position<0||!nullableId(r.previousSceneId)||!nullableId(r.nextSceneId)||!(r.restoredAt===null||typeof r.restoredAt==='string'))invalid();
   if(r.restoredAt!==null&&(typeof r.restoredSceneId!=='string'||!r.restoredSceneId))invalid();
  }
  for(const r of p.scriptSnapshots){if(!object(r)||!Array.isArray(r.scenes))invalid();text(r,['at','scriptText']);for(const s of r.scenes)scene(s);uniqueRows(r.scenes);}
  for(const r of p.iterations)if(typeof r.title!=='string'||typeof r.evidence!=='string'||typeof r.at!=='string'||typeof r.status!=='string')invalid();
  uniqueRows(p.versions);
  for(const v of p.versions){file(v);text(v,['name','platform','source','status','createdAt']);if(!/^[0-9a-f]{64}$/.test(v.sha256))invalid();}
  if(p.recoverySourceProjectIds!==undefined&&(!Array.isArray(p.recoverySourceProjectIds)||p.recoverySourceProjectIds.some(x=>typeof x!=='string'||!x)))invalid();
  if(p.recoveredFromProjectId!==undefined&&(typeof p.recoveredFromProjectId!=='string'||!p.recoveredFromProjectId))invalid();
  if(p.workflowChoiceState!==undefined||p.workflowChoiceRecoveryHistory!==undefined){
   const c=globalThis.ShiliuWorkflowChoices,owners=new Set([p.id,p.recoveredFromProjectId,...(p.recoverySourceProjectIds||[])]);
   if(!c)invalid();
   const states=[];if(p.workflowChoiceState!==undefined)states.push(p.workflowChoiceState);
   if(p.workflowChoiceRecoveryHistory!==undefined){if(!Array.isArray(p.workflowChoiceRecoveryHistory))invalid();states.push(...p.workflowChoiceRecoveryHistory);}
   for(const state of states){try{c.validateState(state);for(const step of ['script','storyboard'])for(const candidate of state.steps[step].candidates){if(candidate.clientContract==='shiliu.local-script-candidate.v1'){if(!globalThis.ShiliuScriptCandidates)invalid();globalThis.ShiliuScriptCandidates.validateRecordedCandidate(candidate,step);}}}catch{invalid();}if(!owners.has(state.projectId))invalid();}
  }
  if(p.localRenderJobs!==undefined){
   if(!Array.isArray(p.localRenderJobs))invalid();const jobs=new Set(),owners=new Set([p.id,p.recoveredFromProjectId,...(p.recoverySourceProjectIds||[])]);
   for(const j of p.localRenderJobs){if(!object(j)||typeof j.jobId!=='string'||!j.jobId||jobs.has(j.jobId)||!/^[0-9a-f]{64}$/.test(j.sourceHash)||!object(j.snapshot)||j.snapshot.jobId!==j.jobId||!owners.has(j.snapshot.projectId))invalid();jobs.add(j.jobId);text(j,['exportedAt','status']);try{const c=globalThis.ShiliuEffectsContract||globalThis.ShiliuRenderContract;c.validateSnapshot(j.snapshot);if(j.snapshot.effects!==undefined?j.schema!==(j.snapshot.effects.transitions===undefined?c.effectSchema:c.transitionSchema):(j.schema!==undefined&&j.schema!==(c.legacySchema||c.schema)))invalid();}catch{invalid();}}
  }
  // Revalidate stored association metadata on reload/recovery. Actual media
  // bytes are checked again by readFile; this is not a signed provenance proof.
  for(const v of p.versions){
   const r=v.localRenderReceipt;
   if(r===null){if(v.source!=='用户导入文件')invalid();continue;}
   if(!object(r)||v.source!=='本地 FFmpeg 剪接'||r.source!=='local_ffmpeg'||!object(r.output))invalid();
   const j=p.localRenderJobs?.find(j=>j.jobId===r.jobId),owners=new Set([p.id,p.recoveredFromProjectId,...(p.recoverySourceProjectIds||[])]);
   const c=globalThis.ShiliuEffectsContract||globalThis.ShiliuRenderContract;
   if(!(c.receiptMatches?c.receiptMatches(r,j):r.schema==='shiliu.local-render-receipt.v1'))invalid();
   if(!j||!owners.has(j.snapshot.projectId)||r.projectId!==j.snapshot.projectId||r.sourceHash!==j.sourceHash||r.output.sha256!==v.sha256||r.output.sizeBytes!==v.sizeBytes)invalid();
   const o=r.output,settings=j.snapshot.settings;
   for(const key of ['width','height','durationSeconds','fps'])if(!Number.isFinite(o[key])||o[key]<=0)invalid();
   if(o.mimeType!=='video/mp4'||o.width!==settings.width||o.height!==settings.height||o.fps!==settings.fps)invalid();
   const duration=j.snapshot.timeline.reduce((n,c)=>n+c.durationSeconds,0),tolerance=Math.max(.15,j.snapshot.timeline.length/settings.fps+.05);
   if(Math.abs(o.durationSeconds-duration)>tolerance)invalid();
  }
 }
 if(value.activeProjectId!==null&&!ids.has(value.activeProjectId))invalid();
 return structuredClone(value);
}
function mergeLocalWorkspaces(before,latest){
 const merged=upgradeWorkspace(before),other=upgradeWorkspace(latest),byId=new Map(merged.projects.map(p=>[p.id,p]));
 for(const project of other.projects){
  if(!byId.has(project.id)){merged.projects.push(structuredClone(project));continue;}
  if(JSON.stringify(byId.get(project.id))===JSON.stringify(project))continue;
  const copy=structuredClone(project);copy.recoverySourceProjectIds=[...new Set([project.id,project.recoveredFromProjectId,...(project.recoverySourceProjectIds||[])].filter(Boolean))];copy.recoveredFromProjectId=project.id;copy.id=id('project');copy.title+='（其他页面恢复副本）';
  merged.projects.push(copy);
 }
 // Preserve both complete originals in recovery snapshots. Never guess a
 // winning value for unknown top-level fields or merge content field by field.
 merged._localRevision=other._localRevision;return merged;
}
Object.assign(exports,{SCHEMA,id,now,defaultWorkspace,createProject,newScene,validateReferenceLink,upgradeWorkspace,mergeLocalWorkspaces});
};

modules["src/api.js"]=async function(exports){
'use strict';
// NEW error type only, required by the preserved scene-edits module.
// There is no gateway, endpoint, network request, or simulated API response.
class ServiceError extends Error{constructor(message,options={}){super(message);this.name='ServiceError';Object.assign(this,options);}}
exports.ServiceError=ServiceError;
};

modules["src/store.js"]=async function(exports,load){
// Newly reconstructed IndexedDB implementation. Not recovered original code.
const {defaultWorkspace,id,now,upgradeWorkspace}=await load("src/domain.js");
const failure=(code,message,cause)=>Object.assign(new Error(message),{code,...cause?{cause}:{}});
function storageFailure(cause){
  if(cause?.code&&typeof cause.code==='string')return cause;
  if(cause?.name==='QuotaExceededError')return failure('LOCAL_STORAGE_QUOTA_EXCEEDED','浏览器存储空间不足；未宣称保存成功，请保留当前页面并导出备份',cause);
  return failure('LOCAL_STORAGE_FAILED','浏览器本地保存失败：'+(cause?.message||String(cause||'事务已中止')),cause);
}
function revisionOf(workspace){
  if(workspace===undefined)return 0;
  if(workspace===null||typeof workspace!=='object'||Array.isArray(workspace))throw failure('LOCAL_WORKSPACE_INVALID','本地工作区记录无效，未把损坏记录当作空工作区');
  const revision=Object.hasOwn(workspace,'_localRevision')?workspace._localRevision:0;
  if(!Number.isSafeInteger(revision)||revision<0)throw failure('LOCAL_WORKSPACE_INVALID','本地版本记录无效，未覆盖原数据');
  return revision;
}
class WorkspaceStore {
  constructor(indexedDB,namespace='shiliu-local-workbench'){
    this.indexedDB=indexedDB;this.namespace=namespace;this.revision=0;this.db=null;this._opening=null;this._generation=0;this._cancelOpening=null;
    // Keep the established database name; version 2 prevents unupdated version-1 clients from reopening it.
    this.databaseName='shiliu-reconstructed-v1:'+String(namespace);
  }
  async open(){
    if(this.db){
      // Explicit IDBDatabase.close() does not fire the abnormal-close event.
      // Probe with a readonly transaction instead of returning a stale handle.
      try{this.db.transaction('workspace','readonly');return this;}
      catch(error){if(error?.name!=='InvalidStateError')throw storageFailure(error);this.db=null;}
    }
    if(this._opening)return this._opening;
    if(!this.indexedDB?.open)throw failure('LOCAL_STORAGE_UNAVAILABLE','当前浏览器未提供 IndexedDB，不能可靠保存项目和文件');
    const generation=this._generation;let cancel;
    const pending=new Promise((resolve,reject)=>{
      let settled=false,request,upgradeTransaction;
      const rejectOnce=error=>{if(!settled){settled=true;reject(storageFailure(error));}};
      cancel=()=>{rejectOnce(failure('LOCAL_STORAGE_CLOSED','本地数据库打开已由当前页面关闭；未重新启用迟到连接'));try{upgradeTransaction?.abort();}catch{}};
      this._cancelOpening=cancel;
      try{request=this.indexedDB.open(this.databaseName,2);}catch(error){rejectOnce(error);return;}
      request.onupgradeneeded=event=>{
        const db=request.result;upgradeTransaction=request.transaction;
        if(settled||generation!==this._generation){try{request.transaction?.abort();}catch{}db.close();return;}
        if(!db.objectStoreNames.contains('workspace'))db.createObjectStore('workspace');
        if(!db.objectStoreNames.contains('files'))db.createObjectStore('files');
        if(!db.objectStoreNames.contains('recovery')){const copies=db.createObjectStore('recovery',{autoIncrement:true});copies.createIndex('id','id',{unique:true});}
        // One atomic pre-upgrade workspace snapshot; files and existing recovery rows stay in place.
        if(event.oldVersion===1){
          const tx=request.transaction,ws=tx.objectStore('workspace'),saved=ws.get('current');
          saved.onsuccess=()=>{try{if(settled||generation!==this._generation){tx.abort();return;}if(saved.result!==undefined){
            upgradeWorkspace(saved.result); // Validate before committing the upgrade; preserve original bytes.
            tx.objectStore('recovery').add({kind:'recovery_copy',id:id('recovery'),createdAt:now(),source:'共用工作区升级前快照（1 → 2）',workspace:structuredClone(saved.result)});
          }}catch(error){rejectOnce(error);tx.abort();}};
        }
      };
      request.onerror=()=>rejectOnce(request.error);
      request.onblocked=()=>rejectOnce(failure('LOCAL_STORAGE_BLOCKED','其他页面正在使用此候选数据库；请先保存并关闭相关页面后重新打开'));
      request.onsuccess=()=>{
        const db=request.result;
        if(settled||generation!==this._generation){db.close();cancel();return;}
        settled=true;this.db=db;
        db.onversionchange=()=>{db.close();if(this.db===db)this.db=null;};
        db.onclose=()=>{if(this.db===db)this.db=null;};
        resolve(this);
      };
    });
    this._opening=pending;
    try{return await pending;}finally{if(this._opening===pending)this._opening=null;if(this._cancelOpening===cancel)this._cancelOpening=null;}
  }
  close(){const db=this.db,cancel=this._cancelOpening;this._generation++;this.db=null;this._opening=null;this._cancelOpening=null;cancel?.();db?.close();}
  _transaction(name,mode,perform){
    if(!this.db)return Promise.reject(failure('LOCAL_STORAGE_NOT_OPEN','本地数据库未打开，请保留当前更改后重新打开工作台'));
    return new Promise((resolve,reject)=>{
      let tx,value,reason;
      const abort=error=>{reason=storageFailure(error);try{tx.abort();}catch{reject(reason);}};
      try{tx=this.db.transaction(name,mode);}catch(error){reject(storageFailure(error));return;}
      tx.oncomplete=()=>resolve(value);
      tx.onerror=event=>{reason ||= storageFailure(event.target?.error||tx.error);};
      tx.onabort=()=>reject(reason||storageFailure(tx.error));
      try{perform(tx.objectStore(name),result=>{value=result;},abort);}catch(error){abort(error);}
    });
  }
  async load(){
    const value=await this._transaction('workspace','readonly',(store,result)=>{const request=store.get('current');request.onsuccess=()=>result(request.result===undefined?defaultWorkspace():request.result);});
    this.revision=revisionOf(value);return value;
  }
  async save(value){
    const snapshot=structuredClone(value),expected=this.revision;
    if(!snapshot||typeof snapshot!=='object'||Array.isArray(snapshot))throw failure('LOCAL_WORKSPACE_INVALID','工作区记录格式无效，未覆盖原数据');
    revisionOf(snapshot);
    if(!Number.isSafeInteger(expected)||expected<0)throw failure('LOCAL_WORKSPACE_INVALID','当前页面的本地版本无效，未覆盖原数据');
    const next=await this._transaction('workspace','readwrite',(store,result,abort)=>{
      const request=store.get('current');
      request.onsuccess=()=>{try{
        if(revisionOf(request.result)!==expected)throw failure('LOCAL_WORKSPACE_CONFLICT','其他页面已保存更新；当前更改仍保留，请使用本地冲突恢复合并后再保存');
        const revision=expected+1;
        if(!Number.isSafeInteger(revision))throw failure('LOCAL_WORKSPACE_INVALID','本地版本无法递增，未覆盖原数据');
        store.put({...snapshot,_localRevision:revision},'current');result(revision);
      }catch(error){abort(error);}};
    });
    this.revision=next;return next;
  }
  async putFile(key,file){
    return this._transaction('files','readwrite',(store,result)=>{store.put(file,key);result(key);});
  }
  async getFile(key){
    return this._transaction('files','readonly',(store,result)=>{const request=store.get(key);request.onsuccess=()=>result(request.result);});
  }
  async saveRecoveryCopy(workspace,source){
    const copy={kind:'recovery_copy',id:id('recovery'),createdAt:now(),source,workspace:structuredClone(workspace)};
    await this._transaction('recovery','readwrite',store=>{store.add(copy);});return structuredClone(copy);
  }
  async listRecoveryCopies(){
    return this._transaction('recovery','readonly',(store,result)=>{const request=store.getAll();request.onsuccess=()=>result(request.result.reverse());});
  }
  async getRecoveryCopy(key){
    const copy=await this._transaction('recovery','readonly',(store,result)=>{const request=store.index('id').get(key);request.onsuccess=()=>result(request.result);});
    if(!copy)throw failure('LOCAL_RECOVERY_NOT_FOUND','找不到该本地恢复快照');return copy;
  }
}
Object.assign(exports,{WorkspaceStore});
};

modules["src/scene-edits.js"]=async function(exports,load){
const {ServiceError}=await load("src/api.js");
const {id,now}=await load("src/domain.js");

function sceneIndex(project,sceneId){const index=project?.scenes?.findIndex(row=>row.id===sceneId)??-1;if(index<0)throw new ServiceError('镜头已不存在，未改动其他镜头',{code:'SCENE_NOT_FOUND'});return index;}
function changed(project){project.scenes.forEach((row,index)=>{row.number=index+1});project.scriptDirty=true;}
function moveScene(project,sceneId,delta){
 if(![-1,1].includes(delta))throw new ServiceError('移动方向无法识别',{code:'INVALID_SCENE_MOVE'});
 const from=sceneIndex(project,sceneId),to=from+delta;
 if(to<0||to>=project.scenes.length)return false;
 const [row]=project.scenes.splice(from,1);project.scenes.splice(to,0,row);changed(project);return true;
}
function removeScene(project,sceneId){
 const index=sceneIndex(project,sceneId),row=project.scenes[index];project.removedScenes ||= [];
 const removal={id:id('removed_scene'),scene:structuredClone(row),position:index,previousSceneId:project.scenes[index-1]?.id||null,nextSceneId:project.scenes[index+1]?.id||null,removedAt:now(),restoredAt:null};
 project.removedScenes.push(removal);project.scenes.splice(index,1);changed(project);return removal;
}
function restoreScene(project,removalId){
 const removal=project?.removedScenes?.find(row=>row.id===removalId);
 if(!removal)throw new ServiceError('待恢复镜头记录不存在',{code:'REMOVED_SCENE_NOT_FOUND'});
 if(removal.restoredAt)return null;
 const scene=structuredClone(removal.scene);
 if(project.scenes.some(row=>row.id===scene.id)){scene.restoredFromSceneId=scene.id;scene.id=id('scene');}
 const next=project.scenes.findIndex(row=>row.id===removal.nextSceneId),previous=project.scenes.findIndex(row=>row.id===removal.previousSceneId);
 const position=next>=0?next:previous>=0?previous+1:Math.min(removal.position,project.scenes.length);
 project.scenes.splice(position,0,scene);removal.restoredAt=now();removal.restoredSceneId=scene.id;changed(project);return scene;
}

Object.assign(exports,{moveScene,removeScene,restoreScene});
};

const cache=new Map();function load(name){if(!modules[name])return Promise.reject(new Error('Unknown local module: '+name));if(!cache.has(name)){const out={};cache.set(name,modules[name](out,load).then(()=>out));}return cache.get(name);}globalThis.ShiliuLocalModules={load};})();
