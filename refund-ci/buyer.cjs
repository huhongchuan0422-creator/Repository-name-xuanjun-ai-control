const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const mod = {exports:{}};
vm.runInNewContext(fs.readFileSync(process.argv[2],'utf8'), {module:mod,require:()=>({})});
const page=mod.exports('orders');
const mall='f-love-mall';
const record=(state,fulfillment_state,scene=mall)=>({scene,order:{state},fulfillment_state});
assert(page.orderMatchesFilter(record('SUCCESS'),'pickup'));
assert(!page.orderMatchesFilter(record('SUCCESS'),'unshipped'));
assert(page.orderMatchesFilter(record('SUCCESS','COMPLETED'),'completed'));
assert(!page.orderMatchesFilter(record('SUCCESS','COMPLETED'),'pickup'));
assert(page.orderMatchesFilter(record('REFUNDED','COMPLETED'),'after-sale'));
assert(page.orderMatchesFilter(record('SUCCESS',null,'delivery'),'unshipped'));
assert(!page.orderMatchesFilter(record('SUCCESS',null,'delivery'),'pickup'));
console.log('PICKUP_FILTER_PASS');
const ref='mall_test';
let saved=null;
let count=0;
Object.assign(page,{
  scene:'f-love-mall',
  session:{async commerce(scene,operation,params){
    assert.equal(scene,'f-love-mall');
    assert.equal(params.reference,ref);
    if(operation==='refund_current') return {reference:ref,application:saved};
    assert.equal(operation,'refund_apply');
    count++;
    assert.equal(params.amount_minor,3000);
    assert.notEqual(params.application_id,'old');
    saved={...params,user_id:'buyer',status:'SUBMITTED',opinion:'',revision:1};
    return saved;
  }},
  setData(update){Object.assign(this.data,update)},
  prepareConsumerRead(){},
  orderReadContext(){return {session:this.session,scene:this.scene,user:'buyer',reference:ref}},
  orderReadCurrent(req){return req.reference===this.data.reference},
  beginConsumerRequest(){return {...this.orderReadContext(),application:this.data.refundApplication,reason:this.data.refundReason,amount:this.data.refundAmount}},
  consumerRequestCurrent(){return true},
  finishConsumerRequest(){}
});
Object.assign(page.data,{reference:ref,orderDetails:{reference:ref,fulfillment_state:'COMPLETED',order_state:'SUCCESS',amount_yuan:'30.00'},commerceEnabled:true});
(async()=>{
  saved={reference:ref,application_id:'old',revision:2,status:'REJECTED',user_id:'buyer',amount_minor:3000,reason:'original',opinion:'missing details'};
  await page.openMallRefund();
  assert.equal(page.data.refundCurrent.opinion,'missing details');
  page.reapplyMallRefund();
  assert.equal(page.data.refundApplication,'');
  page.data.refundReason='   ';
  await page.requestRefund();
  assert.equal(count,0);
  page.data.refundReason='  damaged  ';
  page.data.refundAmount='0.01';
  await page.requestRefund();
  assert.equal(saved.reason,'damaged');
  await page.requestRefund();
  assert.equal(count,1);
  for(const status of ['AWAITING_RETURN','EXECUTION_RESERVED','COMPLETED']){
    saved={...saved,status,revision:saved.revision+1,return_instructions:'Store A'};
    await page.openMallRefund();
    assert.equal(page.data.refundCurrent.status,status);
    assert.equal(page.data.refundCurrent.return_instructions,'Store A');
  }
  console.log('BUYER_RETURN_FLOW_PASS');
})().catch(error=>{console.error(error);process.exitCode=1});