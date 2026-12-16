import './vendor/local-modules.js';
import './vendor/draft-session-0569eb2d.js';
const domain=await globalThis.ShiliuLocalModules.load('src/domain.js');
export const provenance={parser:'ShiliuDraftSession.parseReferenceVideoLink',domain:'DraftSession.domain.validateReferenceLink',release:'5210e83e1aa49189026c7c1a89b0f3dd03b0ebda'};
export function referenceFromText(originalText,kind='link',selected=null){
 const parsed=globalThis.ShiliuDraftSession.parseReferenceVideoLink(originalText);
 const url=domain.validateReferenceLink(parsed.href);const normal=u=>{const x=new URL(u);if(x.hostname==='cdn.jsdelivr.net')x.pathname=x.pathname.replace(/^(\/gh\/[^/]+\/[^/%]+)%40([^/]+\/)/,'$1@$2');return x.href;};const normalized=normal(url);if(selected&&normal(selected.url)!==normalized)selected=null;
 return {kind,originalShareText:originalText,canonicalUrl:url,mediaUrl:selected?.mediaUrl||normalized,resolution:{originalCanonical:url,normalizedMedia:normalized,pinnedPublisherCommit:selected?.publisherCommit??null},workRef:selected?{id:selected.id,title:selected.title,evidenceRef:selected.evidenceRef,matchBasis:'selected catalog URL; media content not yet verified'}:null,rightsRef:selected?.rightsRef??null,acquisition:{mode:'manual-allowed-view',status:'LINK_SAVED_NOT_MEDIA_RESOLVED'},parser:provenance};
}
export function searchCatalog(query,catalog){const q=query.trim().toLocaleLowerCase();return q?catalog.filter(x=>(x.title+' '+x.id+' '+x.url).toLocaleLowerCase().includes(q)):[];}
export async function streamFrames(video,url,{start=0,end=2,canvas=document.createElement('canvas')}={}){
 const frames=[];canvas.width=32;canvas.height=18;const ctx=canvas.getContext('2d',{willReadFrequently:true});
 video.crossOrigin='anonymous';video.src=url;video.playbackRate=1;
 await new Promise((resolve,reject)=>{video.onloadedmetadata=resolve;video.onerror=()=>reject(Error('MEDIA_LOAD_FAILED '+(video.error?.message||video.error?.code)));});
 if(start)await new Promise((resolve,reject)=>{video.onseeked=resolve;video.onerror=reject;video.currentTime=start;});
 const stop=Math.min(end,video.duration),originalSource=video.currentSrc;
 let lastPresented=null,firstPresented=null,missedPresented=0;const qualityStart=video.getVideoPlaybackQuality();const startQuality={totalVideoFrames:qualityStart.totalVideoFrames,droppedVideoFrames:qualityStart.droppedVideoFrames};
 await new Promise((resolve,reject)=>{
  let callback;
  const done=()=>{if(callback!==undefined)video.cancelVideoFrameCallback(callback);video.pause();resolve();};
  const tick=async(now,meta)=>{
   try{
    if(meta.mediaTime>=stop){done();return;}
    if(meta.mediaTime>=start){
     ctx.drawImage(video,0,0,32,18);const rgba=ctx.getImageData(0,0,32,18).data,rgb=new Uint8Array(32*18*3);
     for(let p=0,q=0;p<rgba.length;p+=4){rgb[q++]=rgba[p];rgb[q++]=rgba[p+1];rgb[q++]=rgba[p+2];}
     const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',rgb))].map(x=>x.toString(16).padStart(2,'0')).join('');
     if(lastPresented!==null)missedPresented+=Math.max(0,meta.presentedFrames-lastPresented-1);lastPresented=meta.presentedFrames;firstPresented??=meta.presentedFrames;
     frames.push({mediaPtsUs:Math.round(meta.mediaTime*1e6),presentedFrames:meta.presentedFrames,sha256:hash,rgbBase64:btoa(String.fromCharCode(...rgb))});
    }
    callback=video.requestVideoFrameCallback(tick);
   }catch(e){video.pause();reject(Error('FRAME_READ_FAILED '+e.message));}
  };
  video.onended=done;video.onerror=()=>reject(Error('MEDIA_DECODE_FAILED '+video.error?.message));callback=video.requestVideoFrameCallback(tick);video.play().catch(reject);
 });
 if(!frames.length)throw Error('NO_READABLE_FRAMES');
 const qualityEnd=video.getVideoPlaybackQuality();const coverageCounters={start:startQuality,end:{totalVideoFrames:qualityEnd.totalVideoFrames,droppedVideoFrames:qualityEnd.droppedVideoFrames},sampledFrames:frames.length,presentedSpanCount:lastPresented-firstPresented+1,firstPresented,lastPresented,firstMediaPtsUs:frames[0].mediaPtsUs,lastMediaPtsUs:frames.at(-1).mediaPtsUs,interpretation:'Presented span and video quality counters are recorded; boundary-loaded frames and dropped frames prevent equating callbacks with all decoded frames.'};
 return {coverageCounters,mode:'authorized-stream-frames',sourceUrl:url,actualCurrentSrc:originalSource,range:{start,end:stop},clockDomain:'media-pts',captureElapsedUs:null,missedPresented,coverage:missedPresented?'PARTIAL_PRESENTED_FRAME_GAPS':'PRESENTED_FRAMES_CAPTURED_TOTAL_DECODED_COVERAGE_UNVERIFIED',frames};
}

// Actual Commons API, separate from the bundled local catalog. No media proxy.
export async function searchCommons(query,{fetcher=globalThis.fetch}={}){
 const u=new URL('https://commons.wikimedia.org/w/api.php');
 for(const [k,v] of Object.entries({action:'query',generator:'search',gsrnamespace:'6',gsrsearch:'filetype:video '+query,gsrlimit:'3',prop:'imageinfo',iiprop:'url|mime|extmetadata',format:'json',formatversion:'2',origin:'*'}))u.searchParams.set(k,v);
 const r=await fetcher(u.href,{mode:'cors',credentials:'omit'});if(!r.ok)throw Error('COMMONS_SEARCH_HTTP_'+r.status);
 const body=await r.json();if(body.error)throw Error('COMMONS_SEARCH_API_'+body.error.code);
 const plain=s=>String(s??'').replace(/<[^>]*>/g,' ').replace(/\s+/g,' ').trim();
 return {endpoint:u.href,status:r.status,results:(body.query?.pages??[]).map(p=>{
  const i=p.imageinfo?.[0],m=i?.extmetadata??{},value=k=>plain(m[k]?.value);
  return {id:'commons:'+p.pageid,title:p.title,url:i?.descriptionurl,mediaUrl:i?.url,mime:i?.mime,evidenceRef:i?.descriptionurl,
   rightsRef:{license:value('LicenseShortName'),licenseUrl:value('LicenseUrl'),attribution:value('Attribution')||value('Artist'),credit:value('Credit'),source:i?.descriptionurl},
   searchProvenance:{provider:'Wikimedia Commons API',endpoint:u.href,pageId:p.pageid},
   knownMediaFailure:['File:WEB Clip.webm','File:Clip presentazione.webm','File:Felix Nartey - clip.webm'].includes(p.title)?'PREVIOUS_HTTP_403_NOT_RETRIED':null};
 }).filter(x=>x.mediaUrl&&x.mime?.startsWith('video/')&&x.rightsRef.license)};
}
