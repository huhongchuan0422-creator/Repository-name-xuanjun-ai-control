import {chromium} from 'playwright';
import {spawn} from 'node:child_process';
import {readFile,writeFile,mkdir,rm} from 'node:fs/promises';
import {existsSync} from 'node:fs';
import {createHash} from 'node:crypto';
import path from 'node:path';
import assert from 'node:assert/strict';
const root=path.dirname(new URL(import.meta.url).pathname);
const state=path.join(root,'test-output');
await mkdir(state,{recursive:true});
const ready=path.join(state,'ready.json');
const sha=b=>createHash('sha256').update(b).digest('hex');
let server,browser;
async function startServer(){
 await rm(ready,{force:true});
 server=spawn('python3',[path.join(root,'server.py'),'--state',state,'--ready',ready],{stdio:['ignore','pipe','pipe']});
 let errors='';server.stderr.on('data',x=>errors+=x);
 for(let i=0;i<300&&!existsSync(ready);i++){if(server.exitCode!==null)throw new Error('SERVER_FAILED '+errors);await new Promise(r=>setTimeout(r,100));}
 const origin=JSON.parse(await readFile(ready,'utf8')).origin;
 const r=await fetch(origin+'/health');assert.equal(r.status,200);assert.equal((await r.json()).status,'B_ISOLATED_READY');
 return origin;
}
async function stopServer(){if(server&&server.exitCode===null){server.kill('SIGTERM');await new Promise(r=>server.once('exit',r));}}
async function playEnded(page){
 await page.locator('#play').click();
 await page.waitForFunction(()=>window.BPlaybackProof?.ended===true,{},{timeout:20000});
 const v=await page.evaluate(()=>window.BPlaybackProof);
 assert.equal(v.rate,1);assert.ok(v.elapsedMs>=5500);assert.ok(v.frames>0);assert.ok(Math.abs(v.currentTime-v.duration)<0.05);return v;
}
async function downloadFile(page,expected,outfile){
 const pending=page.waitForEvent('download');await page.locator('#download').click();const d=await pending;await d.saveAs(outfile);
 const b=await readFile(outfile);assert.equal(sha(b),expected);return {sha256:sha(b),bytes:b.length};
}
const evidence={version:'B-workbench-browser-v2',sourceRun:49759959836,fixtureRerun:false,productionTouched:false};
try{
 let origin=await startServer();evidence.endpointHealth={ok:true,scope:'runner-loopback'};
 browser=await chromium.launch({headless:true});
 let context=await browser.newContext({acceptDownloads:true});
 let page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(origin);await page.waitForFunction(()=>window.BReady===true);
 const manifest=await (await fetch(origin+'/api/manifest')).json();
 assert.equal(manifest.baseline.sha256,'cf82e14f92424c89e384b2de69793fddc8ce99dad424cc49c9742f41bf3299ef');
 evidence.baselineDownload=await downloadFile(page,manifest.baseline.sha256,path.join(state,'baseline-downloaded.mp4'));
 evidence.baselinePlayback=await playEnded(page);
 await page.screenshot({path:path.join(state,'B-baseline-ended.png'),fullPage:true});
 for(const [id,value] of [['cut-1','1.0'],['cut-2','3.2'],['cut-3','4.2']]){await page.locator('#'+id).fill(value);await page.locator('#'+id).press('Tab');}
 for(const [i,material] of ['material-4','material-2','material-1','material-2'].entries())await page.locator('#material-'+(i+1)).selectOption(material);
 const share='7.35 合成分享原文\nhttps://example.invalid/video/fixture-01 尾部口令 ABC';
 await page.locator('#share-text').fill(share);
 await page.locator('#save').click();await page.waitForFunction(()=>document.querySelector('#save-status').textContent.includes('revision 2'));
 const disk=JSON.parse(await readFile(path.join(state,'project.json'),'utf8'));
 assert.deepEqual(disk.timeline.cuts.map(c=>c.us),[1000000,3200000,4200000]);assert.deepEqual(disk.timeline.cuts.map(c=>c.detectedUs),[1200000,3600000,4400000]);
 assert.equal(disk.sourceInfo.shareTextOriginal,share);assert.equal(disk.timeline.clockDomain,'media-pts');
 await page.reload();await page.waitForFunction(()=>window.BReady);
 assert.equal(await page.locator('#cut-1').inputValue(),'1');
 evidence.refreshReadback=true;
 await context.close();await stopServer();
 origin=await startServer();
 context=await browser.newContext({acceptDownloads:true});page=await context.newPage();
 await page.goto(origin);await page.waitForFunction(()=>window.BReady);
 const reopened=await page.evaluate(()=>window.BLoadedProject);
 assert.deepEqual(reopened,disk);evidence.serverRestartAndNewBrowserContextReadback=true;
 await page.locator('#render').click();await page.waitForFunction(()=>!!window.BRenderReceipt,{},{timeout:90000});
 const render=await page.evaluate(()=>window.BRenderReceipt);evidence.render=render;
 assert.equal(render.projectRevision,2);assert.deepEqual(render.slots.map(x=>x.durationUs),[1000000,2200000,1000000,1800000]);
 assert.deepEqual(render.slots.map(x=>x.materialId),['material-4','material-2','material-1','material-2']);
 assert.notEqual(render.output.sha256,manifest.baseline.sha256);assert.equal(render.output.durationSeconds,6);assert.equal(render.output.videoFrames,150);assert.deepEqual(render.output.tracks,['video','audio']);
 evidence.newDownload=await downloadFile(page,render.output.sha256,path.join(state,'B-edited-downloaded.mp4'));
 evidence.newPlayback=await playEnded(page);
 await page.screenshot({path:path.join(state,'B-edited-ended.png'),fullPage:true});
 evidence.pageErrors=errors;assert.equal(errors.length,0);
 evidence.browserVersion=browser.version();evidence.status='PASS_REAL_BROWSER_SAVE_REOPEN_RENDER_DOWNLOAD_ENDED';
 await writeFile(path.join(state,'B-browser-evidence.json'),JSON.stringify(evidence,null,2));
 console.log(JSON.stringify(evidence));
} catch(e){
 evidence.status='FAIL';evidence.firstError=String(e.stack||e);await writeFile(path.join(state,'B-browser-evidence.json'),JSON.stringify(evidence,null,2));console.error(e);process.exitCode=1;
} finally {if(browser)await browser.close();await stopServer();}
