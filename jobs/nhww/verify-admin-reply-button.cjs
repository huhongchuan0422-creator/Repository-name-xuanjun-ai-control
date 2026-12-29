const assert = require('node:assert/strict');
const { chromium } = require('playwright');

(async () => {
  const base = 'https://xuanjunai.xin/nhww/';
  const html = await (await fetch(base + 'admin.html')).text();
  const script = html.match(/live-scheme1\.js\?v=[^"']+/)[0];
  const source = await (await fetch(base + script)).text();
  const start = source.indexOf('function projectAdministratorDirectReply(c){');
  const end = source.indexOf('function projectAdministratorDelegate(c){', start);
  assert.ok(start >= 0 && end > start);
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage();
    const dialogs = [];
    page.on('dialog', async dialog => {
      dialogs.push(dialog.type());
      await dialog.accept();
    });
    let loads = 0;
    await page.route('https://fixture.invalid/', async route => {
      loads++;
      await route.fulfill({ contentType: 'text/html', body: '<main><div class="content-stack"><section>Fixture</section></div></main>' });
    });
    await page.goto('https://fixture.invalid/');
    await page.addScriptTag({ content: `
      const entry='admin',signedInAdmin=true,page={id:'P05'},E={dirty:false,values:()=>[]};
      let deltaDirty=false;
      addEventListener('input',()=>{E.dirty=true;deltaDirty=true;});
      addEventListener('beforeunload',event=>{if(E.dirty||deltaDirty){event.preventDefault();event.returnValue='';}});
      const get=async(url,options)=>options
        ? await new Promise(resolve=>window.complete=()=>resolve({status:200,json:{ok:true}}))
        : {status:200,json:{version:1}};
      ${source.slice(start,end)}
      projectAdministratorDirectReply({id:'SYNTHETIC',stage:'待回复'});
    ` });
    await page.getByRole('button',{ name:'填写答复' }).click();
    await page.getByLabel('家长答复').fill('合成答复');
    await page.getByLabel('处理原因').fill('合成验收');
    await page.getByRole('button',{ name:'发布答复并办结' }).click();
    const busy=page.getByRole('button',{ name:'正在发布并办结…' });
    assert.equal(await busy.isDisabled(),true);
    assert.deepEqual(await busy.evaluate(el=>{
      const css=getComputedStyle(el);
      return [css.color,css.backgroundColor,css.opacity,el.getAttribute('aria-busy')];
    }),['rgb(255, 255, 255)','rgb(121, 55, 29)','1','true']);
    await Promise.all([page.waitForEvent('load'),page.evaluate(()=>{ window.complete(); })]);
    assert.equal(loads,2);
    assert.deepEqual(dialogs,[]);
    console.log('PASS: white text during pending submission and no unsaved-changes dialog on success reload');
  } finally {
    await browser.close();
  }
})().catch(error=>{console.error(error);process.exitCode=1;});
