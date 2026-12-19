'use strict';
const assert = require('node:assert/strict');
const {spawn} = require('node:child_process');
const {createInterface} = require('node:readline');
const {once} = require('node:events');
const {readFile} = require('node:fs/promises');
const path = require('node:path');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');

const root = path.resolve(__dirname, '..');
const origin = 'https://xuanjunai.xin';
const files = new Map([
 ['geo-v4/live.html','text/html'], ['geo-v4/app.js','application/javascript'],
 ['geo-v4/styles.css','text/css'], ['geo-v4/ecosystem.css','text/css'],
 ['src/geo-v4-runtime.js','application/javascript'], ['src/geo-v4-http-service.js','application/javascript'],
 ['src/api.js','application/javascript'], ['src/geo.js','application/javascript'],
]);

async function check(browser, width, scoped) {
 const child = spawn('python3', ['-B','-m','tests.pr122_customer_geo_page_fixture',...(scoped?['--account-geo']:[])], {
  cwd:root, stdio:['pipe','pipe','inherit'],
 });
 const exited = once(child, 'exit');
 const lines = createInterface({input:child.stdout})[Symbol.asyncIterator]();
 const read = async () => {
  const line = await lines.next();
  assert.equal(line.done, false, 'GEO HTTP fixture exited');
  return JSON.parse(line.value);
 };
 const context = await browser.newContext({viewport:{width,height:900},serviceWorkers:'block'});
 let requests = Promise.resolve();
 try {
  const hello = await read();
  assert.equal(hello.ready, true);
  await context.route('**/*',async route => {
   const req=route.request(), url=new URL(req.url());
   if(url.origin!==origin)return route.abort();
   if(url.pathname.startsWith('/customer/center/api/')){
    const task=requests.then(async () => {
     const headers={};
     const browserHeaders=await req.allHeaders();
     for(const name of ['content-type','x-csrf-token','cookie','origin']){
      const value=browserHeaders[name];
      if(value)headers[name]=value;
     }
     child.stdin.write(JSON.stringify({url:url.pathname,browser_session:true,options:{
      method:req.method(), headers, body:req.postData(), credentials:'same-origin',
     }})+'\n');
     const value=await read();
     await route.fulfill({status:value.status,json:value.body,
      headers:value.set_cookie?{'set-cookie':value.set_cookie}:{},
     });
    });
    requests=task;
    await task;
    return;
   }
   const centerFiles={
    '/customer/center/':['index.html','text/html'],
    '/customer/center/app.js':['app.js','application/javascript'],
    '/customer/center/app.css':['app.css','text/css'],
   };
   if(Object.hasOwn(centerFiles,url.pathname)){
    const [name,contentType]=centerFiles[url.pathname];
    const body=await readFile(path.join(root,'deploy','pr122-customer-center','ui',name));
    return route.fulfill({contentType,body});
   }
   const prefix='/customer/workspace/geo/';
   if(url.pathname.startsWith(prefix)){
    const asset=url.pathname.slice(prefix.length)||'index.html';
    const allowed=['index.html','app.js','detail-pages.js','styles.css','ecosystem.css','readability.css'];
    if(!allowed.includes(asset)&&!(asset.startsWith('src/')&&files.has(asset)))return route.abort();
    const body=await readFile(path.join(root,'clients','saas-console','geo-v7',asset));
    const contentType=asset.endsWith('.js')?'application/javascript':asset.endsWith('.css')?'text/css':'text/html';
    return route.fulfill({contentType,body});
   }
   const relative=url.pathname.slice(1), contentType=files.get(relative);
   if(!contentType)return route.fulfill({status:404,body:''});
   const body=await readFile(path.join(root,'clients','saas-console',relative));
   await route.fulfill({contentType,body});
  });
  const page=await context.newPage();
  const errors=[];
  page.on('pageerror',error=>errors.push(error.message));
  await page.goto(origin+'/customer/workspace/geo/?project=project-a');
  await page.getByRole('link',{name:'登录统一账号'}).click();
  await page.waitForURL(url=>url.pathname==='/customer/center/'&&url.hash==='#xj-geo?project=project-a');
  const login=page.locator('#login');
  await login.locator('[name="email"]').fill('owner@example.com');
  await login.locator('[name="password"]').fill('correct-password-123');
  const loginResponse=page.waitForResponse(r=>r.url().endsWith('/customer/center/api/login'));
  await login.getByRole('button',{name:'登录',exact:true}).click();
  const initial=await loginResponse;
  if(!initial.ok()){
   const report=await initial.json();
   throw Error('Isolated Center login rejected: '+initial.status()+' '+(report.error||'unknown'));
  }
  assert.ok((await context.cookies(origin)).some(cookie=>cookie.httpOnly),'Center login must set an HttpOnly cookie');
  await page.waitForFunction(()=>location.pathname==='/customer/workspace/geo/'||document.querySelector('#projects button'));
  if(new URL(page.url()).pathname==='/customer/center/'){
   await page.locator('#projects button').first().click();
  }
  await page.waitForURL(url=>url.pathname==='/customer/workspace/geo/'&&url.searchParams.get('project')==='project-a');
  await page.locator('#geo-runtime-guard').waitFor({state:'detached'});
  await page.goto(origin+'/customer/center/#xj-geo?project=project-b');
  await page.getByText('当前账号无权访问指定项目。',{exact:true}).waitFor();
  assert.equal(new URL(page.url()).pathname,'/customer/center/');
  await page.goto(origin+'/customer/workspace/geo/?project=project-a&project=project-b');
  await page.locator('.demobar').getByText('当前账号无权访问该项目',{exact:true}).or(
   page.locator('.demobar').filter({hasText:'当前账号无权访问该项目'})).first().waitFor();
  await page.goto(origin+'/customer/center/#https://untrusted.invalid/');
  if(scoped){
   await page.getByText(/账号已就绪，可从 GEO 入口访问已授权的项目/).waitFor();
   assert.equal(await page.locator('#workspace').isVisible(),false);
  }else await page.locator('#projects button').first().waitFor();
  assert.equal(new URL(page.url()).pathname,'/customer/center/');
  assert.ok(await page.evaluate(()=>sessionStorage.getItem('xj_csrf')));
  if(scoped)assert.equal((await control('enable-search-fixture')).controlled,'synthetic-search-enabled');
  await page.goto(origin+(scoped?'/customer/workspace/geo/':'/geo-v4/live.html')+'?project=project-a');
  await page.locator('.livebadge').filter({hasText:/^真实服务$/}).waitFor({state:'attached'});
  assert.equal(await page.locator('.livebadge').textContent(),'真实服务');
  const brand=page.locator('#geo-brand-start');
  if(scoped){
   assert.equal(await page.locator('#brandurl').inputValue(),'https://example.invalid/');
   await page.locator('.setupgrid .sourcebox').filter({hasText:/预计搜索次数/}).waitFor();
   await page.locator('#brandname').fill('隔离品牌');
   await page.evaluate(()=>document.querySelector('main').append(document.createTextNode(' ')));
   assert.equal(await page.locator('#brandname').inputValue(),'隔离品牌');
   await page.locator('.formactions button').click();
   await page.waitForURL(url=>url.hash==='#diagnosis');
   await brand.getByRole('heading',{name:'隔离品牌'}).waitFor();
  }else{
   await brand.locator('[name="name"]').fill('隔离品牌');
   await brand.locator('[name="website"]').fill('https://example.invalid/');
   await brand.getByRole('button',{name:'保存品牌资料'}).click();
   await brand.getByText('品牌资料已保存。',{exact:true}).waitFor();
  }
  assert.equal(await brand.getByRole('button',{name:'开始 AI 诊断'}).isDisabled(),!scoped);
  const settings=page.locator('#geo-sampling-settings');
  if(!scoped){
  await settings.locator('summary').click();
  await settings.locator('[name="language"]').fill('zh-CN');
  await settings.locator('[name="market"]').fill('not fixed');
  await settings.locator('[name="question_set"]').fill('synthetic-v1');
  await settings.getByRole('button',{name:'保存采样设置'}).click();
  await settings.getByText('采样设置已保存。',{exact:true}).waitFor();
  await page.reload();
  await page.locator('#geo-runtime-guard').waitFor({state:'detached'});
  await settings.locator('summary').click();
  assert.equal(await settings.locator('[name="language"]').inputValue(),'zh-CN');
  assert.equal(await settings.locator('[name="question_set"]').inputValue(),'synthetic-v1');
  }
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
  const sources=panel.getByRole('list',{name:'原回答引用'});
  assert.equal(await sources.getByRole('link',{name:fields.citations}).getAttribute('href'),fields.citations);
  await sources.getByText('同官网域名，正文待核',{exact:false}).waitFor();
  assert.ok(evidence.includes('联网状态 未证实'));
  if(scoped)assert.ok(evidence.includes('录入时品牌 隔离品牌 · https://example.invalid/'));
  assert.deepEqual(errors,[]);
  const separate=await context.newPage();
  await separate.goto(origin+'/geo-v4/live.html?project=project-a');
  await separate.locator('#geo-runtime-guard').waitFor({state:'detached'});
  assert.equal(await separate.evaluate(()=>sessionStorage.getItem('xj_csrf')),null);
  assert.equal(await separate.locator('.livebadge').textContent(),'真实服务未核实');
  console.log('Center login, same-tab GEO write/readback, and new-tab protection passed at viewport '+width);

  async function control(name){
   await requests;
   child.stdin.write(JSON.stringify({control:name})+'\n');
   return read();
  }
  if(!scoped)assert.equal((await control('enable-search-fixture')).controlled,'synthetic-search-enabled');
  await page.goto(origin+'/customer/workspace/geo/?project=project-a#overview');
  await page.locator('#geo-runtime-guard').waitFor({state:'detached'});
  await settings.locator('summary').click();
  if(!scoped){
  await settings.locator('[name="profile_id"]').selectOption('synthetic-search');
  await settings.getByRole('button',{name:'保存采样设置'}).click();
  await settings.getByText('采样设置已保存。',{exact:true}).waitFor();
  }
  const start=brand.getByRole('button',{name:'开始 AI 诊断'});
  const preview=brand.locator('.geo-query-preview');
  await preview.locator('summary').click();
  assert.equal(await preview.locator('li').textContent(),'Which official page explains the example service?');
  await brand.locator('[name="name"]').fill('待保存品牌');
  assert.ok(await start.isDisabled());
  await brand.locator('[name="name"]').fill('隔离品牌');
  assert.ok(await start.isEnabled());
  await settings.locator('[name="market"]').fill('other');
  assert.ok(await start.isDisabled());
  await settings.locator('[name="market"]').fill('not fixed');
  assert.ok(await start.isEnabled());
  assert.equal((await control('drain-search-fixture')).state,'IDLE');
  if(scoped)console.log('Brand-only setup with signed URL, search preview and unsaved edit protection passed at '+width);
  await start.click();
  await brand.getByText(/已有诊断任务等待执行或回执/).waitFor();
  assert.equal(await start.isDisabled(),true);
  assert.equal((await control('drain-search-fixture')).state,'COMPLETED');
  if(width<600)await page.getByRole('button',{name:'打开导航'}).click();
  await page.locator('#nav button[onclick="go(\'diagnosis\')"]').click();
  const runPanel=page.locator('#geo-search-receipts');
  await runPanel.locator('summary').click();
  await runPanel.getByRole('button',{name:'刷新运行状态'}).click();
  await runPanel.getByText(/搜索回执已齐/).waitFor();
  await runPanel.getByRole('button',{name:'查看本题原回答'}).click();
  await runPanel.getByText('已读取本题原回答。',{exact:true}).waitFor();
  assert.match(await runPanel.locator('pre').textContent(),/The example service is described/);
  assert.equal(await runPanel.getByRole('link',{name:'Example about'}).getAttribute('href'),'https://example.invalid/about');
  assert.deepEqual(errors,[]);
  console.log('GEO automatic queue, synthetic worker, and source readback passed at viewport '+width);
  await page.goto(origin+'/customer/workspace/geo/?project=project-a#setup');
  await page.locator('.setupgrid .tag').filter({hasText:'已保存品牌资料'}).waitFor();
  assert.equal(await page.locator('.setupgrid input').count(),2);
  assert.equal(await page.locator('#brandurl').inputValue(),'https://example.invalid/');
  assert.equal(await page.locator('#brandname').inputValue(),'隔离品牌');
  await page.locator('.formactions button').click();
  await page.waitForURL(url=>url.hash==='#diagnosis'&&url.pathname==='/customer/workspace/geo/');
  await page.locator('#geo-brand-start').getByRole('heading',{name:'隔离品牌'}).waitFor();
  assert.equal((await control('check-site')).state,'READY');
  await brand.getByRole('button',{name:'刷新官网检查'}).click();
  await brand.getByText(/正文可读 · 规范地址指向本页/).waitFor();
  await settings.locator('summary').click();
  assert.equal(await settings.locator('select[name="question_set"] option:checked').textContent(),'隔离品牌核验题库');
  await settings.getByText(/当前设置可用，计划搜索 1 次/).waitFor();
  await settings.locator('summary').click();
  await runPanel.locator('summary').click();
  await runPanel.getByRole('button',{name:'查看本题原回答'}).click();
  await runPanel.getByText('已读取本题原回答。',{exact:true}).waitFor();
  assert.deepEqual(errors,[]);
  await page.evaluate(()=>window.go('plan'));
  const review=page.locator('#geo-review-items');
  await review.getByText('Example service public description.',{exact:true}).waitFor();
  assert.equal(await review.getByRole('link',{name:'核对官网原文'}).getAttribute('href'),'https://example.invalid/about');
  await review.getByRole('button',{name:'生成 AI 改稿'}).click();
  await review.getByText('改稿已排队').waitFor();
  assert.equal((await control('drain-draft-fixture')).state,'READY');
  assert.equal((await control('drain-draft-fixture')).state,'IDLE');
  await review.getByRole('button',{name:'刷新改稿状态'}).click();
  await review.getByText('Draft for review from the supplied source.').waitFor();
  await review.getByText('等待官网送审版本').waitFor();
  const submit=review.getByRole('button',{name:'确认此稿并送审'});
  for(const change of ['replace-preview','revoke-preview']){
   await control('bind-preview');
   await page.reload();
   await page.evaluate(()=>window.go('plan'));
   await submit.waitFor();
   await control(change);
   const response=page.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/geo/command'));
   await submit.click();
   assert.equal((await response).status(),409);
   assert.equal((await control('review-count')).requests,0);
  }
  assert.equal((await control('bind-preview')).controlled,'bound');
  await page.reload();
  await page.locator('#geo-runtime-guard').waitFor({state:'detached'});
  await page.evaluate(()=>window.go('plan'));
  await review.getByRole('button',{name:'确认此稿并送审'}).click();
  await review.getByText(/^改动单号 change_/).waitFor();
  await review.getByText(/回答引用了指定事实页/).waitFor();
  assert.equal((await control('review-count')).requests,1);
  assert.equal(await review.getByRole('button',{name:'确认此稿并送审'}).count(),0);
  await page.locator('#geo-review-items').getByRole('button',{name:'查看回答和来源'}).click();
  await runPanel.getByText('已读取本题原回答。',{exact:true}).waitFor();
  assert.equal(await runPanel.getByRole('link',{name:'Example about'}).getAttribute('href'),'https://example.invalid/about');
  assert.deepEqual(errors,[]);
  await page.evaluate(()=>window.go('results'));
  const comparison=page.locator('#geo-search-comparison');
  await comparison.getByRole('button',{name:'对比上一轮'}).click();
  await comparison.getByText(/尚无可对比的两轮记录/).waitFor();
  await page.evaluate(()=>window.go('diagnosis'));
  await brand.getByRole('button',{name:'开始 AI 诊断'}).click();
  await brand.getByText(/已有诊断任务等待执行或回执/).waitFor();
  assert.equal((await control('drain-search-fixture')).state,'COMPLETED');
  await page.reload();
  await page.locator('#geo-runtime-guard').waitFor({state:'detached'});
  await page.evaluate(()=>window.go('results'));
  await comparison.getByRole('button',{name:'对比上一轮'}).click();
  await comparison.getByText(/可比 1 \/ 1 题/).waitFor();
  await comparison.getByText(/前后两轮分别有 1 题和 1 题引用该页/).waitFor();
  await comparison.getByRole('button',{name:'查看两轮原回答'}).click();
  await comparison.getByRole('heading',{name:'后一轮'}).waitFor();
  assert.equal(await comparison.getByRole('link',{name:'Example about'}).count(),2);
  await page.evaluate(()=>window.go('plan'));
  await review.getByText(/本轮可用调用次数已用完/).waitFor();
  assert.equal(await review.getByRole('button',{name:'生成 AI 改稿'}).count(),0);
  assert.equal(await review.getByRole('button',{name:'查看回答和来源'}).count(),1);
  assert.equal((await control('drain-draft-fixture')).state,'IDLE');
  await page.evaluate(()=>window.go('overview'));
  await page.locator('.metric').filter({hasText:'官网同域链接出现率'}).getByText('100.0%',{exact:true}).waitFor();
  await page.locator('.metric').filter({hasText:'无提示品牌提及率'}).getByText('0.0%',{exact:true}).waitFor();
  await page.locator('.metric').filter({hasText:'本轮计划 1 题'}).getByText('1',{exact:true}).waitFor();
  assert.deepEqual(errors,[]);
  console.log('V7 brand save, diagnosis, plan, evidence and baseline check passed at viewport '+width);
 } finally {
  await context.close();
  child.stdin.end();
  await exited;
 }
}

(async () => {
 const browser=await chromium.launch({headless:true});
 try {
  for(const scoped of [false,true])for(const width of [1440,390]){
   await check(browser,width,scoped);
   console.log((scoped?'ACCOUNT_GEO_V1':'FULL')+' verified at '+width);
  }
 } finally {
  await browser.close();
 }
})().catch(error => {console.error(error);process.exitCode=1;});
