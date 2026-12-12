import test from 'node:test';
import assert from 'node:assert/strict';
import {makeGeoHttpService} from '../src/geo-v4-http-service.js';

const subject={project_id:'geo-example',tenant_id:'tenant-example',customer_id:'customer-example'};
const actor={actorId:'editor-example'};
const observationId='a'.repeat(64);
const requestId='request-example';

function transport(fetcher,values=new Map()){
 const storage={
  getItem:key=>values.get(key)||null,
  setItem:(key,id)=>values.set(key,id),
  removeItem:key=>values.delete(key)
 };
 return makeGeoHttpService({fetcher,requestId:()=>requestId,csrf:()=>'',storage:()=>storage});
}

test('lost import response is recovered by the exact request without another write',async()=>{
 const values=new Map();
 const command={type:'IMPORT_OBSERVATION',project_id:subject.project_id,tenant_id:subject.tenant_id,form:{}};
 const first=transport(async(url,{body})=>{
  assert.ok(url.endsWith('/geo/command'));
  assert.equal(JSON.parse(body).idempotency_key,requestId);
  throw Error('response lost');
 },values);

 await assert.rejects(first.command(command,actor),{message:'GEO_TRANSPORT_RESULT_UNKNOWN',uncertain:true});

 const calls=[];
 const restored=transport(async(url,{body})=>{
  const operation=url.split('/').at(-1);
  calls.push(operation);
  if(operation==='snapshot')return Response.json({...subject,last_command:{request_id:'another-request',state:'SUCCEEDED'}});
  assert.equal(operation,'command-status');
  assert.deepEqual(JSON.parse(body),{...subject,request_id:requestId});
  return Response.json({request_id:requestId,state:'SUCCEEDED',method:'MANUAL',observation_id:observationId});
 },values);

 await assert.rejects(restored.command(command,actor),{message:'GEO_COMMAND_QUERY_REQUIRED',uncertain:true});
 const otherActor=await restored.snapshot(subject,{actorId:'other-editor'});
 assert.equal(otherActor.recovered_command,undefined);
 const result=await restored.snapshot(subject,actor);
 assert.deepEqual(calls,['snapshot','snapshot','command-status']);
 assert.equal(result.recovered_command.observation_id,observationId);
 assert.equal(values.size,0);
});

test('readback must echo the observation identifier before returning evidence',async()=>{
 const invalid=transport(async(url,{body})=>{
  assert.ok(url.endsWith('/geo/observation'));
  assert.deepEqual(JSON.parse(body),{...subject,observation_id:observationId});
  return Response.json({observation_id:'b'.repeat(64),method:'MANUAL',evidence:{question:'different result'}});
 });
 await assert.rejects(
  invalid.observation({...subject,observation_id:observationId}),
  {message:'GEO_OBSERVATION_RECEIPT_MISMATCH'}
 );

 const valid=transport(async()=>Response.json({observation_id:observationId,method:'MANUAL',evidence:{online:null}}));
 const record=await valid.observation({...subject,observation_id:observationId});
 assert.equal(record.evidence.online,null);
});

test('search readback must match the requested run and question',async()=>{
 const query={...subject,run_id:'geo-example-run',question_id:'example-question'};
 const service=transport(async(url,{body})=>{
  assert.ok(url.endsWith('/geo/search-receipt'));
  assert.deepEqual(JSON.parse(body),query);
  return Response.json({run_id:query.run_id,question_id:'different',receipt:{answers:[]}});
 });
 await assert.rejects(service.searchReceipt(query),{message:'GEO_SEARCH_RECEIPT_MISMATCH'});
});
