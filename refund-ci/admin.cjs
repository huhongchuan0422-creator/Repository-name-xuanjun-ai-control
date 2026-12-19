const fs = require('node:fs');
const {execFileSync} = require('node:child_process');
const assert = require('node:assert/strict');
const panel = fs.readFileSync('refund-ci/portal-mall-refunds.js','utf8');
const css = fs.readFileSync('refund-ci/portal-mall-refunds.css','utf8');
async function exercise() {
  const identity = {csrf:'fake'};
  let record = {reference:'mall_123456',application_id:'test',status:'SUBMITTED',return_required:true,revision:1,amount_minor:1000,reason:'外包装破损'};
  let calls = [];
  let enabled=false;
  window.fetch = async (url, options) => {
    const {operation,params} = JSON.parse(options.body);
    if (operation !== 'mall_refunds') {
      if(operation==='mall_refund_query')return {ok:true,json:async()=>({result:{status:'RESUME_REQUIRED',application_id:'test'}})};
      if (params.expected_revision !== record.revision || params.application_id !== 'test') throw Error('revision');
      calls.push(operation);
      if (operation==='mall_return_approve') {
        if (params.return_instructions!=='柜台 A') throw Error('instructions');
        record = {...record,status:'AWAITING_RETURN',revision:2,return_instructions:params.return_instructions};
      } else if (operation==='mall_return_receive') record = {...record,status:'EXECUTION_RESERVED',revision:3};
    }
    return {ok:true,json:async()=>({result:{records:[record],refund_enabled:enabled}})};
  };
  const app = createPortalMallRefunds(document.querySelector('main'),()=>identity);
  await app.open();
  const button = () => document.querySelector('li button');
  const check = (label) => {
    if (button().textContent!==label || document.documentElement.scrollWidth>innerWidth) throw Error(label);
  };
  check('同意退货');
  await button().onclick();
  if (calls.length) throw Error('missing instructions accepted');
  document.querySelector('textarea').value='柜台 A';
  const approve=button();
  await Promise.all([approve.onclick(),approve.onclick()]);
  check('确认收到退货并退款');
  if(!button().disabled || !document.body.textContent.includes('商城微信退款尚未启用'))throw Error('Unavailable refund action');
  await button().onclick();
  if(calls.length!==1)throw Error('Refund dispatched with disabled policy');
  enabled=true;
  await app.open();
  check('确认收到退货并退款');
  if(!document.querySelector('li').textContent.includes('柜台 A'))throw Error('instructions missing');
  await button().onclick();
  check('刷新退款进度');
  if(calls.join(',')!=='mall_return_approve,mall_return_receive') throw Error('sequence');
  await button().onclick();
  check('继续原退款');
  await button().onclick();
  if(calls.at(-1)!=='mall_refund_approve')throw Error('resume');
  document.body.dataset.passed='yes';
}
const html = '<!DOCTYPE html><meta charset="utf-8"><style>'+css+'</style><main></main><script>'+panel+'\n('+exercise.toString()+')()</script>';
fs.writeFileSync('refund-ci/preview.html',html);
for(const width of [375,1280]){
  const result=execFileSync('google-chrome',['--headless','--disable-gpu','--window-size='+width+',850','--virtual-time-budget=2500','--dump-dom','file://'+process.cwd()+'/refund-ci/preview.html'],{encoding:'utf8',stdio:['ignore','pipe','pipe']});
  assert(result.includes('data-passed="yes"'),result.split('<script>')[0].slice(-1400));
  console.log('Admin return flow passed at width',width);
}