'use strict';
const assert = require('node:assert/strict');
const {spawn} = require('node:child_process');
const {createInterface} = require('node:readline');
const {once} = require('node:events');
const {readFile} = require('node:fs/promises');
const path = require('node:path');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');

const root = path.resolve(__dirname, '..');
const origin = 'https://geo-fixture.example.invalid';
const files = new Map([
 ['geo-v4/live.html','text/html'], ['geo-v4/app.js','application/javascript'],
 ['geo-v4/styles.css','text/css'], ['geo-v4/ecosystem.css','text/css'],
 ['src/geo-v4-runtime.js','application/javascript'], ['src/geo-v4-http-service.js','application/javascript'],
 ['src/api.js','application/javascript'], ['src/geo.js','application/javascript'],
]);

async function check(browser, width) {
 const child = spawn('python3', ['-B','-m','tests.pr122_customer_geo_page_fixture'], {
  cwd:root, stdio:['pipe','pipe','inherit'],
 });
 const exited = once(child, 'exit');
 const lines = createInterface({input:child.stdout})[Symbol.asyncIterator]();
 const read = async () => {
  const line = await lines.next();
  assert.equal(line.done, false, 'GEO HTTP fixture exited');
  return JSON.parse(line.value);
 };
 const context = await browser.newContext({viewport:{width,height:900}});
 let requests = Promise.resolve();
 try {
  const hello = await read();
  assert.equal(hello.ready, true);
  await context.addInitScript(csrf => sessionStorage.setItem('xj_csrf',csrf),hello.csrf);
  await context.route('**/*',async route => {
   const req=route.request(), url=new URL(req.url());
   if(url.origin!==origin)return route.abort();
   if(url.pathname.startsWith('/customer/center/api/')){
    const task=requests.then(async () => {
     const headers={};
     for(const name of ['content-type','x-csrf-token']){
      const value=req.headers()[name];
      if(value)headers[name]=value;
     }
     child.stdin.write(JSON.stringify({url:url.pathname,options:{
      method:req.method(), headers, body:req.postData(), credentials:'same-origin',
     }})+'\n');
     const value=await read();
     await route.fulfill({status:value.status,json:value.body});
    });
    requests=task;
    await task;
    return;
   }
   const relative=url.pathname.slice(1), contentType=files.get(relative);
   if(!contentType)return route.fulfill({status:404,body:''});
   const body=await readFile(path.join(root,'clients','saas-console',relative));
   await route.fulfill({contentType,body});
  });
  const page=await context.newPage();
  const errors=[];
  page.on('pageerror',error=>errors.push(error.message));
  await page.goto(origin+'/geo-v4/live.html?project=project-a');
  await page.locator('#geo-runtime-guard').waitFor({state:'detached'});
  assert.equal(await page.locator('.livebadge').textContent(),'真实服务');
  if(width<600)await page.getByRole('button',{name:'打开导航'}).click();
  await page.locator('#nav button[onclick="go(\'diagnosis\')"]').click();
  const panel=page.locator('#geo-manual-evidence');
  await panel.locator('summary').click();
  const fields={
   question_id:'synthetic-question-browser', question:'Which page is the example source?',
   question_set:'synthetic-v1', entry_point:'synthetic-browser', model:'synthetic-model',
   language:'en', region:'not fixed', source_ref:'synthetic-browser-'+width,
   observed_at:'2026-01-01T00:00:00Z', evidence_sha256:'a'.repeat(64),
   answer:'Synthetic answer for browser verification.', citations:'https://example.invalid/about',
  };
  for(const [name,value] of Object.entries(fields))await panel.locator('[name="'+name+'"]').fill(value);
  assert.equal(await panel.locator('[name="online"]').inputValue(),'UNKNOWN');
  await panel.locator('[name="online"]').selectOption('OFFLINE');
  await panel.locator('[name="online"]').selectOption('UNKNOWN');
  await panel.getByRole('button',{name:'保存人工观察'}).click();
  await panel.getByText('人工观察已保存，可以按观察编号核对。',{exact:true}).waitFor();
  const id=await panel.locator('#geo-observation-id').inputValue();
  assert.match(id,/^[a-f0-9]{64}$/);
  await panel.getByRole('button',{name:'核对观察证据'}).click();
  await panel.getByText('已读取人工观察证据。',{exact:true}).waitFor();
  const evidence=await panel.locator('pre').textContent();
  assert.ok(evidence.includes(fields.answer));
  assert.ok(evidence.includes(fields.citations));
  assert.ok(evidence.includes('联网状态 未证实'));
  assert.deepEqual(errors,[]);
  console.log('GEO manual observation saved and read back at viewport '+width);
 } finally {
  await context.close();
  child.stdin.end();
  await exited;
 }
}

(async () => {
 const browser=await chromium.launch({headless:true});
 try {
  for(const width of [1440,390])await check(browser,width);
 } finally {
  await browser.close();
 }
})().catch(error => {console.error(error);process.exitCode=1;});
