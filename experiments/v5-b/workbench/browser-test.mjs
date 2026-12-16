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
let server,browser,page;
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
 await page.waitForFunction(()=>window.BPlaybackProof?.ended===true || document.querySelector('#error').textContent.length>0,{},{timeout:20000});
 const mediaError=await page.locator('#error').textContent();if(mediaError)throw new Error('MEDIA_PLAYBACK_ERROR '+mediaError);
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
 browser=await chromium.launch({headless:true,channel:process.env.B_BROWSER_CHANNEL||'chromium'});
 let context=await browser.newContext({acceptDownloads:true});
 page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(origin);await page.waitForFunction(()=>window.BReady===true);
 const manifest=await (await fetch(origin+'/api/manifest')).json();
 evidence.initialMedia=await page.locator('#output').evaluate(v=>({canPlayMP4:v.canPlayType('video/mp4; codecs="avc1.42E01E, mp4a.40.2"'),readyState:v.readyState,networkState:v.networkState,error:v.error?{code:v.error.code,message:v.error.message}:null}));
 assert.equal(manifest.baseline.sha256,'cf82e14f92424c89e384b2de69793fddc8ce99dad424cc49c9742f41bf3299ef');
 evidence.scriptBytes=[];
 for(const [name,asset] of Object.entries(manifest.scripts)){const bytes=Buffer.from(await (await fetch(origin+asset.url)).arrayBuffer());assert.equal(sha(bytes),asset.sha256);evidence.scriptBytes.push({name,url:asset.url,sha256:sha(bytes),bytes:bytes.length});}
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
 evidence.status='FAIL';evidence.firstError=String(e.stack||e);
 if(page&&!page.isClosed()){evidence.mediaFailure=await page.locator('#output').evaluate(v=>({readyState:v.readyState,networkState:v.networkState,currentTime:v.currentTime,duration:Number.isFinite(v.duration)?v.duration:null,paused:v.paused,error:v.error?{code:v.error.code,message:v.error.message}:null})).catch(()=>null);evidence.UIError=await page.locator('#error').textContent().catch(()=>null);await page.screenshot({path:path.join(state,'B-first-error.png'),fullPage:true}).catch(()=>{});}await writeFile(path.join(state,'B-browser-evidence.json'),JSON.stringify(evidence,null,2));console.error(e);process.exitCode=1;
} finally {if(browser)await browser.close();await stopServer();}
