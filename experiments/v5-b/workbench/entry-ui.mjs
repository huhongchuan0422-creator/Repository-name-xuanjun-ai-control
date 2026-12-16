import {referenceFromText,searchCatalog,streamFrames,searchCommons} from './source-entry.mjs';
import {planPersonCut} from './person-cut.mjs';
import {compareShots,saveLearnedVersion} from './template-learning.mjs';
const $=s=>document.querySelector(s),post=async(url,v)=>{const r=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(v)});const x=await r.json();if(!r.ok)throw Error(x.error);return x;};
let source=null,selected=null;const restrictions=await (await fetch('/api/source-restrictions')).json();let accessBlock=await (await fetch('/api/source-access-status')).json();const restricted=u=>restrictions.some(x=>new URL(u,location.href).pathname===x.mediaPath)||(accessBlock?.mediaUrl===u&&accessBlock?.upstreamStatus>=400);const catalog=await (await fetch('/api/source-catalog')).json();
window.BRoleAdapters={planPersonCut,compareShots,saveLearnedVersion};
function status(s){$('#source-debug').textContent=s;let human;
 if(s.includes('受限')||s.includes('不可取'))human='來源受限，作品與模板保留；可明確選有權本機素材。';
 else if(s.includes('已重新讀回'))human='已載入參考來源與模板。';
 else if(s.includes('已讀取實際畫格'))human='已讀取獲准畫面並建立鏡頭模板。';
 else if(s.includes('讀取授權串流'))human='正在讀取獲准影片…';
 else if(s.includes('查詢 Wikimedia'))human='正在搜尋授權影片…';
 else if(s.includes('API 返回'))human='搜尋結果已列出，請選擇作品。';
 else if(s.includes('已選實際'))human='已選作品，可讀取獲准影片建立鏡頭模板。';
 else if(s.includes('已保留完整'))human='已保留分享原文，尚未讀取影片。';
 else if(s.includes('MANUAL_ANNOTATION'))human='目前只可手動標點，尚未讀取影片。';
 else if(s.includes('TAB_CAPTURE'))human='分頁錄製尚未接入，可使用有權本機素材。';
 else human='這一步尚未完成，已保留目前資料；詳細原因可展開驗收資訊。';
 $('#entry-status').textContent=human;
}
$('#source-link').onclick=()=>{try{source=referenceFromText($('#source-share').value,'link',selected);source.acquisition.mode=$('#acquisition-mode').value;post('/api/source-entry',source).then(()=>{window.BSourceEntry=source;status('已保留完整分享原文；尚未證實作品取源或接通平台');}).catch(e=>status(e.message));}catch(e){status(e.message);}};
$('#source-search').onclick=async()=>{try{status('查詢 Wikimedia Commons 真實 API 中');const receipt=await searchCommons($('#search-query').value);window.BSearchReceipt=receipt;const results=receipt.results;$('#search-results').replaceChildren();for(const x of results){const b=document.createElement('button');b.textContent=x.title+' · '+x.rightsRef.license+(x.knownMediaFailure?' · 受限紀錄保留，未重試':'');b.disabled=Boolean(x.knownMediaFailure||restricted(x.mediaUrl));b.onclick=()=>{selected=x;$('#source-share').value=x.url;source=referenceFromText(x.url,'search',x);source.searchProvenance=x.searchProvenance;window.BSelectedSearchWork=source;status('已選實際 API 作品；尚未證實媒體可讀');};$('#search-results').append(b);}window.BSearchResults=results;status('API 返回 '+results.length+' 件；媒體讀取另驗');}catch(e){window.BSearchFailure=e.message;status(e.message);}};
$('#source-capture').onclick=async()=>{try{source??=referenceFromText($('#source-share').value,'link',selected);if(restricted(source.mediaUrl||source.canonicalUrl)){window.BSourceFailure='此來源保留受限狀態；不重試，可明確選有權本機素材填模板';status(window.BSourceFailure);return;}const mode=$('#acquisition-mode').value;source.acquisition.mode=mode;if(mode!=='authorized-stream-frames'){source.acquisition.status=mode==='authorized-tab-capture'?'AWAITING_USER_SELECTED_TAB_CAPTURE_NOT_IMPLEMENTED':'MANUAL_ANNOTATION_ONLY_NO_FRAME_ACCESS';await post('/api/source-entry',source);window.BSourceEntry=source;status(source.acquisition.status);return;}status('讀取授權串流畫格中；未先下載原片');const captured=await streamFrames($('#source-video'),source.mediaUrl||source.canonicalUrl,{start:Number($('#stream-start').value),end:Number($('#stream-end').value)});source.acquisition={...captured,frames:undefined};const result=await post('/api/stream-frames',{source, ...captured});window.BStreamReceipt=result;if(result.sourceExportAvailability?.upstreamStatus>=400)accessBlock={mediaUrl:source.mediaUrl, ...result.sourceExportAvailability};window.BCurrentSourceAccessStatus=accessBlock;status('已讀取實際畫格 '+result.frameCount+'；'+captured.coverage+(result.sourceExportAvailability?.available?'；來源匯出綁定可用':'；'+(result.sourceExportAvailability?.reason||'來源處理未驗')));window.dispatchEvent(new CustomEvent('B-project-loaded',{detail:result}));}catch(e){if(source){source.acquisition={...source.acquisition,status:'FAILED',firstError:e.message};await post('/api/source-entry',source).catch(()=>{});}window.BSourceFailure=e.message;status(e.message);}};
const restored=await (await fetch('/api/source-entry')).json();if(restored){source=restored;$('#source-share').value=source.originalShareText??'';$('#acquisition-mode').value=source.acquisition.mode;window.BSourceEntry=source;status('已重新讀回來源紀錄：'+source.acquisition.status+(restricted(source.mediaUrl||source.canonicalUrl)?'；受限原件不重試，請明確選有權本機素材填模板':''));}
window.BEntryReady=true;
