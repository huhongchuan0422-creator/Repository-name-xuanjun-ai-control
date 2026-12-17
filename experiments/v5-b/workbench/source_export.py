"""Export the already captured, licensed source timeline; no search or source substitution."""
import json,subprocess,urllib.request
from urllib.parse import parse_qsl,urlsplit
from server import read_json,atomic_json,digest,media_info

_CC4='https://creativecommons.org/licenses/by/4.0'
_CC4_PAGE_PATH='/wiki/File:Commons_challenge.webm'
_CC4_MEDIA_PATH='/wikipedia/commons/d/d7/Commons_challenge.webm'
_CC4_IMAGEINFO_QUERY=[('utm_campaign','imageinfo'),('utm_content','original'),('utm_source','commons.wikimedia.org')]

def _exact_commons_cc4(work,rights,url):
 if work.get('id')!='commons:181647730' or work.get('title')!='File:Commons challenge.webm' or rights.get('attribution')!='MinorMedia' or rights.get('license')!='CC BY 4.0' or rights.get('licenseUrl') not in (_CC4,_CC4+'/'):return False
 try:
  page=urlsplit(rights.get('source',''));media=urlsplit(url)
  return (page.scheme=='https' and page.netloc=='commons.wikimedia.org' and page.path==_CC4_PAGE_PATH and page.query in ('','oldid=1146116889') and not page.fragment and media.scheme=='https' and media.netloc=='upload.wikimedia.org' and media.path==_CC4_MEDIA_PATH and not media.fragment and sorted(parse_qsl(media.query,strict_parsing=True)) in ([],_CC4_IMAGEINFO_QUERY))
 except (TypeError,ValueError,AttributeError):return False

def _allowed_export_profile(work,rights,url):
 return (isinstance(work,dict) and isinstance(rights,dict) and isinstance(work.get('id'),str) and work['id'].startswith('commons:') and (rights.get('license')=='CC BY-SA 3.0' or _exact_commons_cc4(work,rights,url)))

class _RejectRedirects(urllib.request.HTTPRedirectHandler):
 def redirect_request(self,req,fp,code,msg,headers,newurl):
  return None

def _open_binding_head(url,rights):
 request=urllib.request.Request(url,method='HEAD')
 if rights.get('license')=='CC BY 4.0':
  return urllib.request.build_opener(_RejectRedirects()).open(request,timeout=30)
 return urllib.request.urlopen(request,timeout=30)

def record_source_binding(state,entry,frozen):
 # Same media that the browser actually read; no search, alternative host, or auth request.
 rights=entry.get('rightsRef');work=entry.get('workRef');url=entry.get('mediaUrl')
 if not _allowed_export_profile(work,rights,url):return {'available':False,'reason':'此來源尚無已核同許可匯出綁定'}
 assert url==frozen['sourceUrl']==frozen['actualCurrentSrc']
 from pathlib import Path
 from urllib.parse import urlparse
 if any(urlparse(url).path==r['mediaPath'] for r in read_json(Path(__file__).resolve().parent/'restricted-sources.json')):return {'available':False,'reason':'既有403受限紀錄保留；不重試，可明確選本機有權素材填模板','upstreamStatus':403,'existingRestriction':True}
 with _open_binding_head(url,rights) as r:
  assert r.status in [200,206] and r.headers.get('Access-Control-Allow-Origin')=='*' and r.headers.get('ETag') and (r.headers.get('Content-Type') or '').startswith('video/')
  if rights['license']=='CC BY 4.0':assert r.geturl()==url
  binding={'pageId':int(work['id'].split(':')[1]),'mediaUrl':url,'etag':r.headers['ETag'],'mime':r.headers.get('Content-Type'),'cors':'*','sourceFilePage':rights['source'],'license':rights['license'],'licenseUrl':rights['licenseUrl'],'author':rights['attribution']}
 atomic_json(state/'source-binding.json',binding);return {'available':True,'license':rights['license']}

def export_source(root,state,current):
 entryForRestriction=read_json(state/'source-entry.json') if (state/'source-entry.json').exists() else {}
 from urllib.parse import urlparse
 if any(urlparse(entryForRestriction.get('mediaUrl','')).path==r['mediaPath'] for r in read_json(root/'restricted-sources.json')):raise ValueError('此原來源已記錄403；保留作品與模板，不重試。可明確選擇本機有權素材按模板另作合成')
 if not (state/'source-entry.json').exists() or not (state/'source-binding.json').exists():raise ValueError('此來源尚缺可核的授權與媒體綁定；目前模板合成匯出仍保留')
 entry=read_json(state/'source-entry.json');frozen=read_json(state/'detection-frozen.json');url=entry['mediaUrl'];rights=entry['rightsRef'];t=current['timeline']
 assert t['sourceRef']==url==frozen['sourceUrl']==frozen['actualCurrentSrc']
 assert entry['acquisition']['status']=='ACTUAL_BROWSER_FRAMES_READ' and entry['workRef']['id'] and rights['attribution'] and rights['licenseUrl']
 binding=read_json(state/'source-binding.json');assert _allowed_export_profile(entry['workRef'],rights,url) and url==binding['mediaUrl'] and rights['source']==binding['sourceFilePage'] and rights['license']==binding['license'] and rights['licenseUrl']==binding['licenseUrl'] and rights['attribution']==binding['author'] and int(entry['workRef']['id'].split(':')[1])==binding['pageId']
 with _open_binding_head(url,rights) as r:
  if rights['license']=='CC BY 4.0':assert r.geturl()==url
  status=r.status;etag=r.headers.get('ETag');cors=r.headers.get('Access-Control-Allow-Origin');mime=r.headers.get('Content-Type')
 assert status in [200,206] and etag==binding['etag'] and cors=='*' and mime==binding['mime'] and (mime or '').startswith('video/')
 before=(state/'project.json').read_bytes();frozenBytes=(state/'detection-frozen.json').read_bytes();key=digest(before+json.dumps(binding,sort_keys=True).encode());od=state/'outputs';od.mkdir(exist_ok=True);out=od/f'r{t["revision"]+4000}-{key[:12]}.mp4'
 source=media_info(url);sourceTracks=[s['codec_type'] for s in source['streams']];credit=(('Not broken ('+entry['workRef']['title']+')') if binding['license']=='CC BY 4.0' else entry['workRef']['title'])+' — '+binding['author']+' — '+binding['license']+' — '+binding['licenseUrl']+' — Source: '+rights['source'];change='Adaptation: WebM to H.264 MP4; retained source chronology and captured-template duration; no shot accuracy claim'
 offset=current['sourceInfo'].get('sourceOffsetUs',0)/1e6
 args=['ffmpeg','-v','error','-nostdin','-y','-ss',str(offset),'-i',url,'-t',str(t['endUs']/1e6),'-map','0:v:0','-map','0:a?','-c:v','libx264','-threads','2','-preset','veryfast','-crf','20','-pix_fmt','yuv420p','-fps_mode','passthrough','-c:a','aac','-metadata','copyright='+credit,'-metadata','license='+rights['licenseUrl'],'-metadata','comment='+change,'-movflags','+faststart+use_metadata_tags',str(out)]
 subprocess.run(args,capture_output=True,check=True,timeout=240);subprocess.run(['ffmpeg','-v','error','-xerror','-i',str(out),'-f','null','-'],capture_output=True,check=True,timeout=180)
 info=media_info(out);v=next(s for s in info['streams'] if s['codec_type']=='video');tracks=[s['codec_type'] for s in info['streams']];tags=info['format']['tags'];assert abs(float(info['format']['duration'])-t['endUs']/1e6)<.1 and tracks==sourceTracks;assert tags['license']==rights['licenseUrl'] and binding['author'] in tags['copyright'] and binding['license'] in tags['copyright']
 assert (state/'project.json').read_bytes()==before and (state/'detection-frozen.json').read_bytes()==frozenBytes
 proof={'scope':'same previously API-selected licensed source, original chronology MP4 export; not replacement baseline or search replay','sourceBinding':binding,'sourceHead':{'status':status,'etag':etag,'cors':cors,'mime':mime},'sourceTracks':sourceTracks,'projectSha256':digest(before),'detectionSha256':digest(frozenBytes),'sourceOffsetUs':round(offset*1e6),'cutsUs':[c['us'] for c in t['cuts']],'cutAccuracy':'UNVERIFIED_REQUIRES_POST_EXPORT_REVIEW','output':{'url':'/outputs/'+out.name,'sha256':digest(out.read_bytes()),'bytes':out.stat().st_size,'durationSeconds':float(info['format']['duration']),'videoFrames':int(v['nb_frames']),'tracks':tracks},'license':{'name':rights['license'],'url':rights['licenseUrl'],'attribution':rights['attribution'],'source':rights['source'],'changes':change,'publicDistribution':False},'embeddedMetadata':tags,'fullDecodeExit':0,'parentAndFrozenUnchanged':True};atomic_json(state/'source-export-receipt.json',proof);return proof
