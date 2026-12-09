'use strict';
// F-17: development upload only, intentionally separate from backend acceptance.
// No change to original package, API address, other profile, or upload secret references.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {normalizeUploadKey}=require('./community_mini_key.cjs');
const {reserveRevision}=require('./f0138-revision-fence.cjs');
const VERSION='0.13.8', PIN='d8f3512a938702c7b77f75749d485cdd3c548dfb0725adecf955b10747f6d0f2';
const SHA='738aa53ec26452eda3c38c1ce9b124fb55a9b1ea9f8ff3a5e3e4d2256b1d3b70';
const h=v=>crypto.createHash('sha256').update(v).digest('hex');
const emit=process.stdout.write.bind(process.stdout);
async function run(){
 const projectPath=process.env.F17_PROJECT_DIR,output=process.env.F17_UPLOAD_RECEIPT;
 const terminal=path.join(process.env.HOME,'.f17-intake-738aa53e-20261206','f0138-one-development-upload-attempted');
 const check=(v,c)=>{if(!v)throw Error(c);};
 const receipt={scope:'F17_DEVELOPMENT_UPLOAD_ONLY',version:VERSION,archive_sha256:SHA,run_id:process.env.GITHUB_RUN_ID,attempt:process.env.GITHUB_RUN_ATTEMPT,called_upload:false,published:false,review_submitted:false};
 const save=()=>fs.writeFileSync(output,JSON.stringify(receipt,null,2)+'\n',{mode:0o600});
 let locked=false, calls=0,privateKey;
 try {
  check(process.env.GITHUB_REPOSITORY==='huhongchuan0422-creator/Repository-name-xuanjun-ai-control'&&process.env.GITHUB_REF==='refs/heads/codex/f0138-readonly-f-cashier-20261209'&&process.env.GITHUB_ACTOR_ID==='332398908'&&process.env.GITHUB_EVENT_NAME==='push'&&process.env.GITHUB_RUN_ATTEMPT==='1','F17_WRONG_EXPLICIT_RUN');
  const v=JSON.parse(fs.readFileSync(process.env.F17_INTAKE_RECEIPT,'utf8'));
  check(v.archive_import==='PASS'&&v.app_id_match==='PASS'&&v.verified_source_count===60&&v.archive_sha256===SHA&&v.run_id===process.env.GITHUB_RUN_ID,'F17_ORIGINAL_INTAKE_FAILED');
  const proof=JSON.parse(fs.readFileSync(process.env.F0138_PREPARED_RECEIPT,'utf8'));
  const manifest=JSON.parse(fs.readFileSync(process.env.F0138_PREPARED_MAP,'utf8'));
  const item='pages/profile/index.js', merchant='pages/merchant-join/index.js';
  const names=Object.keys(manifest).sort();
  check(proof.status==='F0138_VERIFIED_ONLY'&&proof.version===VERSION&&proof.run_id===process.env.GITHUB_RUN_ID&&proof.base_archive_sha256===SHA&&proof.source_count===60&&proof.changed.length===5&&proof.changed[0]===item&&proof.changed[1]===merchant&&proof.changed[2]==='session.js'&&proof.changed[3]==='pages/merchant-join/index.wxml'&&proof.changed[4]==='f-collection-code.js'&&proof.upload_allowed===false,'F0138_BAD_PREPARED_RECEIPT');
  check(names.length===60&&manifest[item]==='d2d1f4a7d7ad48202a4785d179d9111df323fe2cff740f17bc8ba10581c1fe5c'&&manifest[merchant]==='01e0e5e32a9114a6261e0d1a3a683ac4a928e413116e284f5cc595bc3b58722f'&&manifest['session.js']==='d00385e13b05bd5f04384cb60f47a39821e176c1acb7eb4d013556287146ff3c'&&manifest['pages/merchant-join/index.wxml']==='04c00380c253924838323da3a57372eb219e347596b876c3ad7f403fd475730b'&&manifest['f-collection-code.js']==='03dff736ef2b422005e88857fabc5be91950c5fa3b3b3edbbac684b33cb92cee','F0138_BAD_PREPARED_MAP');
  const sorted=Object.fromEntries(names.map(k=>[k,manifest[k]]));
  check(h(JSON.stringify(sorted))===proof.prepared_tree_sha256,'F0138_PREPARED_RECEIPT_PIN_MISMATCH');
  const walk=(d,p='')=>fs.readdirSync(d,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(path.join(d,e.name),p+e.name+'/'):[p+e.name]);
  check(JSON.stringify(walk(projectPath).sort())===JSON.stringify(names)&&names.every(n=>/^[A-Za-z0-9_./-]+$/.test(n)&&!n.startsWith('/')&&!n.split('/').includes('..')&&fs.lstatSync(path.join(projectPath,n)).isFile()&&h(fs.readFileSync(path.join(projectPath,n)))===manifest[n]),'F0138_PREPARED_TREE_DIVERGED');
  receipt.prepared_tree_sha256=proof.prepared_tree_sha256;
  const appid=process.env.WECHAT_MINIPROGRAM_APPID||'';
  check(/^wx[0-9a-f]{16}$/.test(appid)&&h(appid)===PIN&&JSON.parse(fs.readFileSync(path.join(projectPath,'project.config.json'),'utf8')).appid===appid,'F17_APPID_MISMATCH');
  check(!fs.existsSync(terminal),'F17_ALREADY_ATTEMPTED_NO_RETRY');
  check(!!process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY,'F17_CI_UPLOAD_KEY_MISSING');
  privateKey=normalizeUploadKey(process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY);
  delete process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY;
  const ci=require(process.env.F17_ORIGINAL_MINI_CI);
  const log=console.log,err=console.error,warn=console.warn,write=process.stdout.write,ewrite=process.stderr.write;
  try {
   console.log=console.error=console.warn=()=>{};
   process.stdout.write=process.stderr.write=()=>true;
   const project=new ci.Project({appid,type:'miniProgram',projectPath,privateKey,ignores:['**/*.test.cjs','node_modules/**/*']});
   const setting={es6:true,es7:true,minify:true};
   const compiled=await ci.getCompiledResult({project,setting,threads:1,onProgressUpdate:()=>{}});
   check(compiled&&Object.keys(compiled).some(x=>x.endsWith('app.js')),'F17_COMPILE_APP_MISSING');
   check(!Object.keys(compiled).filter(x=>x.endsWith('.js')).some(x=>/require\s*\([^)]*\.json/.test(String(compiled[x]))),'F17_COMPILE_RUNTIME_JSON_REQUIRE');
   receipt.compiler_result='PASS';
   reserveRevision({root:path.dirname(terminal),tree:receipt.prepared_tree_sha256,run:process.env.GITHUB_RUN_ID});locked=true;
   receipt.called_upload=true;
   receipt.status='F17_UPLOAD_STARTED_OUTCOME_UNKNOWN_DO_NOT_RETRY';
   fs.writeFileSync(path.join(terminal,'receipt.json'),JSON.stringify(receipt),{mode:0o600});
   save();calls++;
   const result=await ci.upload({project,version:VERSION,desc:'F-17 development version 0.13.8',setting,robot:1,threads:1,onProgressUpdate:()=>{}});
   if(result&&Number.isSafeInteger(result.errCode)&&result.errCode!==0)throw Object.assign(Error('F17_PROVIDER_REJECTED'),{errCode:result.errCode});
   receipt.status='DEVELOPMENT_VERSION_UPLOADED';
   receipt.provider_response_type=typeof result;
   if(result&&typeof result.requestId==='string'&&/^[A-Za-z0-9_-]{6,100}$/.test(result.requestId))receipt.provider_request_id=result.requestId;
  }finally{console.log=log;console.error=err;console.warn=warn;process.stdout.write=write;process.stderr.write=ewrite;}
 }catch(e){
  const c=String(e?.message||'');
  receipt.status=calls?'F17_UPLOAD_FAILED_OR_UNKNOWN_DO_NOT_RETRY':/^F17_[A-Z0-9_]+$/.test(c)?c:'F17_PRE_UPLOAD_SETUP_OR_COMPILE_FAILED';
  const code=e?.errCode??e?.code;
  if(Number.isSafeInteger(code))receipt.provider_error_code=code;
  if(e?.requestId&&typeof e.requestId==='string'&&/^[A-Za-z0-9_-]{6,100}$/.test(e.requestId))receipt.provider_request_id=e.requestId;
  process.exitCode=2;
 }finally{
  privateKey=null;delete process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY;
  if(locked)fs.writeFileSync(path.join(terminal,'receipt.json'),JSON.stringify(receipt),{mode:0o600});
  save();
  emit('F17_DEVELOPMENT_RECEIPT '+JSON.stringify(receipt)+'\n');
 }
}
run().catch(()=>{emit('F17_LOCAL_RECEIPT_WRITE_FAILED_DO_NOT_RETRY\n');process.exitCode=4;});
