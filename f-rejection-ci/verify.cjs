const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const source=fs.readFileSync('project/pages/merchant-join/index.js','utf8');
const markup=fs.readFileSync('project/pages/merchant-join/index.wxml','utf8');
const reason=vm.runInNewContext(source.slice(source.indexOf('function projectedWechatAuditText('),source.indexOf('function projectedWechatParameterFeedback('))+';projectedWechatAuditText');
const provider={field:'bank_account_info.account_bank',field_name:'开户银行',reject_reason:'所选开户银行与开户证明不一致'};
const lines=reason({provider_state:'APPLYMENT_STATE_REJECTED',audit_detail:[provider,provider]});
assert.equal(lines.length,1);
assert.equal(lines[0].reason,provider.reject_reason);
assert.equal(lines[0].group,'bank');
assert.equal(lines[0].step,2);
assert.equal(reason({provider_state:'APPLYMENT_STATE_REJECTED'}).length,0);
assert.match(markup,/bindtap="returnMaterial" data-step="{{item.step}}" data-group="{{item.group}}"/);
assert.match(markup,/bindtap="onOwnerSubmitTap"/);
const {submitApplicantApplication}=require('./project/merchant-submit');
(async()=>{
 let state={application:'original',revision:3,version:5,reviewState:'SUBMITTED_TO_PROVIDER'},posts=0,reads=0;
 const flow={read:async()=>({...state}),current:()=>true,
  queryProvider:async p=>{assert.equal(p.application,'original');reads++;state={...state,reviewState:'CORRECTION',version:6};},
  prepareMaterials:async()=>{state={...state,version:7,revision:4};},
  confirm:async value=>value.reviewState==='CORRECTION',
  submitProvider:async p=>{assert.deepEqual(p,{application:'original',expected_version:7,application_revision:4});posts++;state={...state,reviewState:'SUBMITTED_TO_PROVIDER'};}
 };
 assert.equal((await submitApplicantApplication(flow)).reviewState,'CORRECTION');
 assert.equal(reads,1);
 assert.equal(posts,0);
 assert.equal((await submitApplicantApplication(flow)).reviewState,'SUBMITTED_TO_PROVIDER');
 assert.equal(posts,1);
 const refreshStart=source.indexOf(' refreshApplication(){');
 const refreshEnd=source.indexOf(' workbench(){',refreshStart);
 const refresh=vm.runInNewContext('({'+source.slice(refreshStart,refreshEnd)+'}).refreshApplication');
 let statusReads=0, persistedReads=0;
 const page={current:()=>true,data:{pending:false,dirty:false,application:{application:'original'}},reviewState:'SUBMITTED_TO_PROVIDER',session:{isAuthenticated:()=>true},run:f=>f(),
  request:async(op,args)=>{assert.equal(op,'wechat_status');assert.equal(args.application,'original');statusReads++;throw Object.assign(new Error('timeout'),{networkKind:'TIMEOUT'});},
  load:async id=>{assert.equal(id,'original');persistedReads++;page.reviewState='CORRECTION';}
 };
 await refresh.call(page);
 assert.equal(statusReads,1);
 assert.equal(persistedReads,1);
 assert.equal(page.reviewState,'CORRECTION');
 console.log('F_REJECTION_CORRECTION_TEST_PASS');
})().catch(error=>{console.error(error);process.exitCode=1;});