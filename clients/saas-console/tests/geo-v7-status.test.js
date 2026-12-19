import test from 'node:test';
import assert from 'node:assert/strict';
import {loadGeoRuntime,geoRuntimeNotice} from '../geo-v7/src/geo-v4-runtime.js';

test('V7 distinguishes account-only Center from an empty project list',async()=>{
 const service={snapshot(){assert.fail('no project was selected')}};
 for(const [me,mode] of [
  [{user_id:'owner',account_status:'VERIFIED'},'LOGIN_ONLY'],
  [{user_id:'owner',projects:[]},'NO_PROJECT'],
 ]){
  const runtime=await loadGeoRuntime({api:{me:async()=>me},service,search:''});
  assert.equal(runtime.mode,mode);
  assert.equal(runtime.service,null);
  if(mode==='LOGIN_ONLY')assert.match(geoRuntimeNotice(runtime),/GEO 服务尚未接入/);
 }
});

test('V7 status follows actual search readiness, progress and evidence',()=>{
 const snapshot={actions:{REFRESH_DIAGNOSIS:true,IMPORT_OBSERVATION:true},diagnosis_start:{status:'READY'}};
 const notice=()=>geoRuntimeNotice({mode:'CONNECTED',snapshot});
 assert.match(notice(),/可以开始 AI 诊断/);
 snapshot.diagnosis_run={state:'RUNNING',receipts:3,planned_questions:30};
 assert.match(notice(),/3 \/ 30/);
 snapshot.diagnosis_run.state='PARTIAL';
 snapshot.metrics={status:'READY',valid_answers:{value:27}};
 assert.match(notice(),/27 条有效回答/);
 snapshot.diagnosis_run.state='UNKNOWN';
 assert.match(notice(),/待核对/);
});
