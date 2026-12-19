// Backend transport for the existing __XJ_GEO_CUSTOMER_SERVICE__ hook.
// No origin override, credentials, new account store or automatic retry.
import {BASE,ApiFailure} from './api.js';
export function makeGeoHttpService({
 fetcher=globalThis.fetch,
 csrf=()=>sessionStorage.getItem('xj_csrf')||'',
 requestId=()=>crypto.randomUUID(),
 storage=()=>globalThis.sessionStorage
}={}){
 const pending=new Map();
 const scope=(x,actorId)=>'xj_geo_pending:'+JSON.stringify([actorId||null,x.tenant_id,x.project_id]);
 function readPending(key,actorId){
  if(!actorId)return pending.get(key);
  try{return storage().getItem(key)}
  catch{throw new ApiFailure('GEO_RECEIPT_STORAGE_UNAVAILABLE')}
 }
 function savePending(key,actorId,id){
  if(!actorId){pending.set(key,id);return}
  try{storage().setItem(key,id)}
  catch{throw new ApiFailure('GEO_RECEIPT_STORAGE_UNAVAILABLE')}
 }
 function clearPending(key,actorId){
  if(!actorId){pending.delete(key);return}
  try{storage().removeItem(key)}catch{/* Keep the key for another authoritative lookup. */}
 }
 async function request(op,body,write){
  let r,d;
  try{r=await fetcher(BASE+'geo/'+op,{method:'POST',credentials:'same-origin',cache:'no-store',headers:{'Content-Type':'application/json','X-CSRF-Token':csrf()},body:JSON.stringify(body)})}
  catch{throw new ApiFailure('GEO_TRANSPORT_RESULT_UNKNOWN',0,write)}
  try{d=await r.json()}catch{throw new ApiFailure('GEO_INVALID_SERVER_RESPONSE',r.status,write)}
  if(!r.ok)throw new ApiFailure(d.error||'GEO_REQUEST_REJECTED',r.status,write&&(r.status===408||r.status>=500));
  return d;
 }
 return {
  async observation(body){
   const result=await request('observation',body,false);
   if(result.observation_id!==body.observation_id||result.method!=='MANUAL'||!result.evidence)throw new ApiFailure('GEO_OBSERVATION_RECEIPT_MISMATCH');
   return result;
  },
  async searchReceipt(body){
   const result=await request('search-receipt',body,false);
   if(result.run_id!==body.run_id||result.question_id!==body.question_id||!result.receipt){
    throw new ApiFailure('GEO_SEARCH_RECEIPT_MISMATCH');
   }
   return result.receipt;
  },
  async compareSearch(body){
   const result=await request('search-compare',body,false);
   const matches=body.before_run_id===null
    ?(result.status==='NO_BASELINE'?result.before_run_id===null:/^geo_[a-f0-9]{32}$/.test(result.before_run_id)&&result.before_run_id!==body.after_run_id)
    :result.before_run_id===body.before_run_id;
   if(!matches||result.after_run_id!==body.after_run_id){
    throw new ApiFailure('GEO_SEARCH_COMPARE_RECEIPT_MISMATCH');
   }
   return result;
  },
  async snapshot(body,{actorId}={}){
   const result=await request('snapshot',body,false);
   if(result.tenant_id!==body.tenant_id||result.project_id!==body.project_id||result.customer_id!==body.customer_id)throw new ApiFailure('GEO_SNAPSHOT_SUBJECT_MISMATCH');
   const key=scope(body,actorId),id=readPending(key,actorId);
   if(!id)return result;
   let receipt=result.last_command?.request_id===id?result.last_command:null;
   if(receipt?.state!=='SUCCEEDED'){
    try{
     const exact=await request('command-status',{...body,request_id:id},false);
     if(exact?.request_id===id)receipt=exact;
    }catch{/* An unavailable lookup cannot authorize another write. */}
   }
   if(receipt?.state==='SUCCEEDED'){
    clearPending(key,actorId);
    return {...result,recovered_command:receipt};
   }
   return {...result,pending_command:{request_id:id,state:receipt?.state||'UNKNOWN'}};
  },
  async command(body,{actorId}={}){
   const key=scope(body,actorId);
   if(readPending(key,actorId))throw new ApiFailure('GEO_COMMAND_QUERY_REQUIRED',0,true);
   const id=requestId();
   savePending(key,actorId,id);
   try{
    const result=await request('command',{...body,idempotency_key:id},true);
    if(result.state==='UNKNOWN'||result.query_required)throw new ApiFailure('GEO_COMMAND_QUERY_REQUIRED',202,true);
    if(result.state!=='SUCCEEDED'||result.idempotency_key!==id)throw new ApiFailure('GEO_COMMAND_RECEIPT_MISMATCH',0,true);
    clearPending(key,actorId);return result;
   }catch(error){if(error.uncertain!==true)clearPending(key,actorId);throw error}
  }
 };
}
