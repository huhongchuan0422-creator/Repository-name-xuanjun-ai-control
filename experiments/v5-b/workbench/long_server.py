"""B long-video upload/detect workbench; loopback only, no acquisition services."""
from fractions import Fraction
import bisect,base64,statistics
from role_render import render_live,render_animation
import argparse, hashlib,json,os,pathlib,re,subprocess,tempfile,threading
from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
from urllib.parse import urlparse
from flash_candidate import analyze_media
from stream_detector import detect_frames
from server import atomic_json,read_json,digest,frame_pts,media_info
ROOT=pathlib.Path(__file__).resolve().parent
LOCK=threading.Lock()
def command(a):
 p=subprocess.run(a,capture_output=True,text=True,timeout=240)
 if p.returncode:raise RuntimeError(p.stderr[-2000:])
 return p.stdout

def detect(source,state,threshold):
 # Detector receives only bytes/path and experimental threshold, never expected cuts.
 p=subprocess.run(['ffmpeg','-hide_banner','-i',str(source),'-vf',f"select='gt(scene,{threshold})',showinfo",'-an','-f','null','-'],capture_output=True,text=True,timeout=240)
 if p.returncode:raise RuntimeError(p.stderr[-2000:])
 pts=frame_pts(source);info=media_info(source);end=round(float(info['format']['duration'])*1e6)
 observed=[round(float(s)*1e6) for s in re.findall(r'pts_time:([0-9.]+)',p.stderr)]
 def snap(x):
  at=bisect.bisect_left(pts,x);near=pts[max(0,at-1):min(len(pts),at+1)];return min(near,key=lambda v:(abs(v-x),v))
 cuts=sorted(set(snap(x) for x in observed if 0<x<end))
 proof={'sourceSha256':digest(source.read_bytes()),'algorithm':'ffmpeg select gt(scene,threshold) / showinfo','experimentalThreshold':threshold,'thresholdIsProductDefault':False,'inputContract':'source media bytes only; no template or truth input','rawShowinfoCutsUs':observed,'observedCutsUs':cuts,'ptsAlignment':'nearest actual ffprobe frame PTS, before freeze; no truth input','endUs':end,'frameCount':len(pts),'frozenBeforeTruthComparison':True}
 (state/'detector.log').write_text(p.stderr)
 atomic_json(state/'detection-frozen.json',proof)
 return proof,pts

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--state',required=True);ap.add_argument('--ready',required=True);ap.add_argument('--assets',required=True);ap.add_argument('--threshold',type=float,default=.15);args=ap.parse_args()
 state=pathlib.Path(args.state).resolve();state.mkdir(parents=True,exist_ok=True);assets=pathlib.Path(args.assets).resolve();baseline=assets/'baseline.mp4';reference=state/'reference.mp4';projectfile=state/'project.json';originalfile=state/'original.json';materialsfile=state/'materials.json'
 baseInfo=media_info(baseline);baseFps=Fraction(next(x for x in baseInfo['streams'] if x['codec_type']=='video')['r_frame_rate'])
 manifest={'sourceRun':'B-long-fixed-assets-not-regenerated','baseline':{'sha256':digest(baseline.read_bytes()),'bytes':baseline.stat().st_size},'scripts':{n:{'url':'/'+n,'sha256':digest((ROOT/n).read_bytes())} for n in ['app.js','timeline.mjs','entry-ui.mjs','source-entry.mjs','person-cut.mjs','template-learning.mjs','role-workbench.mjs','compact-ui.mjs']}}
 atomic_json(state/'runtime-manifest.json',manifest)
 def render(p):
  ph=digest(json.dumps(p,sort_keys=True,ensure_ascii=False).encode());key=f"r{p['timeline']['revision']}-{ph[:12]}";od=state/'outputs';od.mkdir(exist_ok=True);out=od/(key+'.mp4');receipt=od/(key+'.json')
  if receipt.exists() and out.exists():
   r=read_json(receipt);assert digest(out.read_bytes())==r['output']['sha256'];atomic_json(state/'latest-output.json',r);return r
  outFps=Fraction(str(p.get('renderFps',baseFps)));t=p['timeline'];edges=[0]+[c['us'] for c in t['cuts']]+[t['endUs']];mats={m['id']:m for m in read_json(materialsfile)};slots=[]
  with tempfile.TemporaryDirectory(dir=state) as tmp:
   tmp=pathlib.Path(tmp);parts=[]
   for i,mid in enumerate(p['materialsBySlot']):
    m=mats[mid];dur=edges[i+1]-edges[i];part=tmp/f'{i}.mp4';parts.append(part)
    materialSource=state/'material-files'/m['fileName'] if m.get('kind')=='uploaded-file' else baseline;materialSha=digest(materialSource.read_bytes());assert materialSha==m.get('sha256',manifest['baseline']['sha256']);materialFps=Fraction(next(x for x in media_info(materialSource)['streams'] if x['codec_type']=='video')['r_frame_rate'])
    command(['ffmpeg','-v','error','-nostdin','-y','-threads','2','-ss',str(m['inUs']/1e6),'-i',str(materialSource),'-r',str(outFps),'-frames:v',str(round(Fraction(edges[i+1],1000000)*outFps)-round(Fraction(edges[i],1000000)*outFps)),'-an','-c:v','libx264','-threads','2','-preset','ultrafast','-crf','22','-pix_fmt','yuv420p',str(part)])
    slots.append({'id':f'slot-{i+1}','timelineInUs':edges[i],'timelineOutUs':edges[i+1],'durationUs':dur,'materialId':mid,'sourceInUs':m['inUs'],'sourceOutUs':m['inUs']+dur,'sourceSha256':materialSha,'sourceFileName':m.get('label','owned-baseline.mp4'),'materialKind':m.get('kind','baseline-segment'),'outputFrameIn':round(Fraction(edges[i],1000000)*outFps),'outputFrameOut':round(Fraction(edges[i+1],1000000)*outFps),'outputRate':str(outFps),'sourceRate':str(materialFps),'slotSha256':digest(part.read_bytes())})
   listing=tmp/'list.txt';listing.write_text(''.join(f"file '{f}'\n" for f in parts));staged=tmp/'out.mp4'
   entry=read_json(state/'source-entry.json') if (state/'source-entry.json').exists() else {};rights=entry.get('rightsRef') if isinstance(entry.get('rightsRef'),dict) else {};credit='Actual picture: '+', '.join(sorted({x['sourceFileName'] for x in slots}))+'; project-authorized owned local materials. Audio: owned baseline AAC; reference footage/audio not used.'
   if rights:credit+=' Template reference: '+str(entry.get('workRef',{}).get('title',''))+' by '+rights.get('attribution','')+'; '+rights.get('license','')+'; '+rights.get('source','')
   metadata=['-metadata','copyright='+credit,'-metadata','comment=New material assembly following saved template; raw reference detection retained; any user edits are recorded separately']
   if rights.get('licenseUrl'):metadata+=['-metadata','license='+rights['licenseUrl']]
   command(['ffmpeg','-v','error','-nostdin','-y','-f','concat','-safe','0','-i',str(listing),'-i',str(baseline),'-map','0:v:0','-map','1:a:0','-c:v','copy','-c:a','aac','-t',str(t['endUs']/1e6),*metadata,'-movflags','+faststart+use_metadata_tags',str(staged)])
   info=media_info(staged);tracks=[s['codec_type'] for s in info['streams']];v=next(s for s in info['streams'] if s['codec_type']=='video');duration=float(info['format']['duration'])
   assert tracks==['video','audio'] and abs(duration-t['endUs']/1e6)<.06
   command(['ffmpeg','-v','error','-xerror','-i',str(staged),'-f','null','-']);os.replace(staged,out)
  r={'version':'B-long-upload-render-v1','projectRevision':t['revision'],'projectSha256':ph,'detectionSha256':digest((state/'detection-frozen.json').read_bytes()),'slots':slots,'renderInvocations':1,'assemblyKind':'selected local material files; not reference source re-edit','audioSourceSha256':manifest['baseline']['sha256'],'sourceAudioKept':False,'credit':credit,'output':{'url':'/outputs/'+out.name,'sha256':digest(out.read_bytes()),'bytes':out.stat().st_size,'durationSeconds':duration,'videoFrames':int(v['nb_frames']),'tracks':tracks},'fullDecodeExit':0};atomic_json(receipt,r);atomic_json(state/'latest-output.json',r);return r
 class Handler(BaseHTTPRequestHandler):
  def log_message(self,*a):pass
  def send(self,b,mime,status=200,download=None):
   total=len(b);content_range=None
   if mime=='video/mp4':
    requested=self.headers.get('Range')
    if requested:
     match=re.fullmatch(r'bytes=(\d*)-(\d*)',requested)
     if not match or not any(match.groups()):
      self.send_response(416);self.send_header('Content-Range','bytes */'+str(total));self.send_header('Content-Length','0');self.end_headers();return
     left,right=match.groups();start=int(left) if left else max(0,total-int(right));end=min(int(right),total-1) if left and right else total-1
     if start>=total or start>end:
      self.send_response(416);self.send_header('Content-Range','bytes */'+str(total));self.send_header('Content-Length','0');self.end_headers();return
     b=b[start:end+1];status=206;content_range=f'bytes {start}-{end}/{total}'
   self.send_response(status);self.send_header('Content-Type',mime);self.send_header('Content-Length',str(len(b)));self.send_header('Cache-Control','no-store')
   if mime=='video/mp4':self.send_header('Accept-Ranges','bytes')
   if content_range:self.send_header('Content-Range',content_range)
   if download:self.send_header('Content-Disposition','attachment; filename="'+download+'"')
   self.end_headers();self.wfile.write(b)
  def js(self,v,status=200):self.send(json.dumps(v,ensure_ascii=False).encode(),'application/json',status)
  def do_GET(self):
   path=urlparse(self.path).path
   if path=='/health':return self.js({'status':'B_ISOLATED_READY'})
   if path=='/api/manifest':return self.js(manifest)
   if path=='/api/current-output':
    r=read_json(state/'latest-output.json') if (state/'latest-output.json').exists() else None
    if r and projectfile.exists():
     ph=digest(json.dumps(read_json(projectfile),sort_keys=True,ensure_ascii=False).encode());f=state/'outputs'/pathlib.Path(r['output']['url']).name
     if r['projectSha256']==ph and f.is_file() and digest(f.read_bytes())==r['output']['sha256']:return self.js(r)
    return self.js(None)
   if path=='/api/project':return self.js(read_json(projectfile) if projectfile.exists() else None)
   if path=='/api/learning-versions':return self.js(sorted(x.stem for x in (state/'learned-versions').glob('*.json')))
   if path=='/api/learning-version':
    from urllib.parse import parse_qs
    version=parse_qs(urlparse(self.path).query).get('version',[''])[0]
    if re.fullmatch(r'[A-Za-z0-9_-]+',version) and (state/'learned-versions'/(version+'.json')).is_file():return self.js(read_json(state/'learned-versions'/(version+'.json')))
    return self.js({'error':'VERSION_NOT_FOUND'},404)
   if path=='/api/measured-learning':return self.js({'candidate':read_json(ROOT/'measured-learning-candidate.json'),'evidence':read_json(ROOT/'measured-learning-evidence.json')})
   if path=='/api/source-access-status':return self.js(read_json(state/'source-access-status.json') if (state/'source-access-status.json').exists() else None)
   if path=='/api/source-restrictions':return self.js(read_json(ROOT/'restricted-sources.json'))
   if path=='/api/source-entry':return self.js(read_json(state/'source-entry.json') if (state/'source-entry.json').exists() else None)
   if path=='/api/source-catalog':return self.js([{'id':'Biscuit-Studio-CCBY4','title':'Biscuit — The Studio CC BY 4.0 60秒動畫','url':'https://cdn.jsdelivr.net/gh/dlaneycreative-design/studio-open@main/biscuit/biscuit-from-stray-dog-to-superhero.mp4','mediaUrl':'https://cdn.jsdelivr.net/gh/dlaneycreative-design/studio-open@6f2e628d62a7a4f7ce57617554e4d2a4e1e499f9/biscuit/biscuit-from-stray-dog-to-superhero.mp4','publisherCommit':'6f2e628d62a7a4f7ce57617554e4d2a4e1e499f9','assetGitBlob':'3a68959abee7209e94d3bf8b087ab12ee0c623ba','rightsRef':'https://www.thestudio.io/osvideo/','evidenceRef':'https://github.com/dlaneycreative-design/studio-open'},{'id':'MDN-flower-CC0','title':'MDN Flower — 官方 CC0 實拍公共 MP4','url':'https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4','rightsRef':'https://github.com/mdn/interactive-examples/blob/main/LICENSE','evidenceRef':'https://interactive-examples.mdn.mozilla.net/pages/tabbed/video.html'},{'id':'BBB-trailer-W3','title':'Big Buck Bunny — CC BY 官方影片預告公共 MP4','url':'https://media.w3.org/2010/05/bunny/trailer.mp4','rightsRef':'https://peach.blender.org/about/','evidenceRef':'https://media.w3.org/2010/05/bunny/'},{'id':'B-independent-flash-control','title':'自有短片：獨立閃光對照','url':'http://'+self.headers['Host']+'/media/entry-control.mp4','rightsRef':'self-authored flash-controls','evidenceRef':'test_flash_candidate.py single_flash'},{'id':'Blender-ToS-2012','title':'Tears of Steel — Blender 官方影片','url':'https://download.blender.org/demo/movies/ToS/tears_of_steel_720p.mov','rightsRef':'https://mango.blender.org/sharing/','evidenceRef':'https://mango.blender.org/download/'}])
   if path=='/api/materials':return self.js(read_json(materialsfile) if materialsfile.exists() else [])
   if path=='/api/detection':return self.js(read_json(state/'detection-frozen.json'))
   if path=='/api/flash-candidate':return self.js(read_json(state/'flash-candidate.json'))
   if path=='/media/entry-control.mp4':return self.send((ROOT/'flash-test-output/single_flash/single_flash.mp4').read_bytes(),'video/mp4')
   if path.startswith('/vendor/'):
    name=path.rsplit('/',1)[1]
    if name in ['draft-session-0569eb2d.js','local-modules.js']:return self.send((ROOT/'vendor'/name).read_bytes(),'text/javascript')
   if path in ['/'+x for x in ['entry-ui.mjs','source-entry.mjs','person-cut.mjs','template-learning.mjs','role-workbench.mjs','compact-ui.mjs']]:return self.send((ROOT/path.lstrip('/')).read_bytes(),'text/javascript')
   static={'/':('index.html','text/html; charset=utf-8'),'/app.js':('app.js','text/javascript'),'/timeline.mjs':('timeline.mjs','text/javascript')}
   if path in static:
    f,m=static[path];return self.send((ROOT/f).read_bytes(),m)
   if path in ['/media/baseline.mp4','/download/baseline.mp4']:return self.send(baseline.read_bytes(),'video/mp4',download='baseline.mp4' if path.startswith('/download') else None)
   if path.startswith('/media/material/'):
    name=path.rsplit('/',1)[1];f=state/'material-files'/name
    if re.fullmatch(r'[0-9a-f]{64}\.mp4',name) and f.is_file():return self.send(f.read_bytes(),'video/mp4')
   if path=='/media/reference.mp4' and reference.exists():return self.send(reference.read_bytes(),'video/mp4')
   if path.startswith('/thumbs/'):
    name=path.rsplit('/',1)[1];f=state/'thumbs'/name
    if re.fullmatch(r'slot-\d+\.jpg',name) and f.is_file():return self.send(f.read_bytes(),'image/jpeg')
   if path.startswith('/outputs/'):
    name=path.rsplit('/',1)[1];f=state/'outputs'/name
    if re.fullmatch(r'r\d+-[0-9a-f]{12}\.mp4',name) and f.is_file():return self.send(f.read_bytes(),'video/mp4',download=name if 'download=1' in self.path else None)
   self.js({'error':'NOT_FOUND'},404)
  def do_POST(self):
   if self.headers.get('Origin') not in [None,'http://'+self.headers.get('Host','')]:return self.js({'error':'ORIGIN_MISMATCH'},403)
   try:
    count=int(self.headers.get('Content-Length','0'));assert 0<count<100_000_000
    body=self.rfile.read(count)
    with LOCK:
     if urlparse(self.path).path=='/api/upload-reference':
      if projectfile.exists():raise ValueError('PROJECT_ALREADY_EXISTS_USE_NEW_STATE')
      reference.write_bytes(body);d,pts=detect(reference,state,args.threshold)
      flash=analyze_media(reference,pts,d['observedCutsUs']);use_flash=urlparse(self.path).query=='flash=1';flash['optedIn']=use_flash;atomic_json(state/'flash-candidate.json',flash)
      effective=flash['proposedCutsUs'] if use_flash else d['observedCutsUs'];d['effectiveCutsUs']=effective;d['flashCorrectionOptedIn']=use_flash
      edges=[0]+effective+[d['endUs']];baseEnd=round(float(media_info(baseline)['format']['duration'])*1e6)
      if baseEnd<d['endUs']:raise ValueError('REPLACEMENT_SHORTER_THAN_REFERENCE')
      mats=[{'id':f'material-{i+1}','inUs':round(round(Fraction(a,1000000)*baseFps)/baseFps*1000000),'outUs':baseEnd} for i,a in enumerate(edges[:-1])];atomic_json(materialsfile,mats)
      p={'timeline':{'version':1,'sourceRef':'sha256:'+d['sourceSha256'],'endUs':d['endUs'],'revision':1,'clockDomain':'media-pts','cuts':[{'id':f'cut-{d["observedCutsUs"].index(u)+1}','detectedUs':u,'us':u} for u in effective],'framePtsUs':pts},'materialsBySlot':[m['id'] for m in mats],'sourceInfo':{'mode':'local-material','shareTextOriginal':'','verifiedWorkRef':{'platform':'local-upload','id':d['sourceSha256']},'captureElapsedUs':None}}
      atomic_json(originalfile,p);atomic_json(projectfile,p);td=state/'thumbs';td.mkdir(exist_ok=True)
      for i,(a,b) in enumerate(zip(edges,edges[1:])):command(['ffmpeg','-v','error','-y','-ss',str((a+b)/2e6),'-i',str(reference),'-frames:v','1',str(td/f'slot-{i+1}.jpg')])
      return self.js({'project':p,'materials':mats,'detection':d})
     if urlparse(self.path).path=='/api/upload-material':
      from urllib.parse import parse_qs
      assert projectfile.exists();name=pathlib.Path(parse_qs(urlparse(self.path).query).get('name',['local-material.mp4'])[0]).name;sha=digest(body);md=state/'material-files';md.mkdir(exist_ok=True);f=md/(sha+'.mp4');f.write_bytes(body);info=media_info(f);v=next(x for x in info['streams'] if x['codec_type']=='video');duration=round(float(info['format']['duration'])*1000000);m={'id':'upload-'+sha[:12],'kind':'uploaded-file','fileName':f.name,'label':name,'sha256':sha,'inUs':0,'outUs':duration,'bytes':len(body),'videoFrames':v.get('nb_frames'),'rightsBasis':'project-authorized local selection; not provider attestation'};mats=read_json(materialsfile)
      prior=next((x for x in mats if x['id']==m['id']),None)
      if prior:assert prior['sha256']==sha
      else:mats.append(m);atomic_json(materialsfile,mats)
      return self.js({'material':m,'materials':mats})
     data=json.loads(body)
     if self.path=='/api/learning-version':
      parent,child=data['parent'],data['child'];assert child['parentVersion']==parent['version'] and child['sourceRef']==parent['sourceRef']==read_json(projectfile)['timeline']['sourceRef'];version=child['version'];assert re.fullmatch(r'[A-Za-z0-9_-]+',version)
      saved={'parent':parent,'child':child,'parentSha256':digest(json.dumps(parent,sort_keys=True).encode())};target=state/'learned-versions'/(version+'.json')
      if target.exists():assert read_json(target)==saved
      atomic_json(target,saved);return self.js(saved)
     if self.path=='/api/export-source':
      from source_export import export_source
      current=read_json(projectfile);assert data['revision']==current['timeline']['revision'];return self.js(export_source(ROOT,state,current))
     if self.path=='/api/character-render':
      from role_candidates import character
      current=read_json(projectfile);assert data['revision']==current['timeline']['revision'];return self.js(character(ROOT,state,data['choice'],data['revision']))
     if self.path=='/api/measured-learning-version':
      current=read_json(projectfile);assert data['revision']==current['timeline']['revision'] and data['accepted'] is True
      candidate=read_json(ROOT/'measured-learning-candidate.json');assert data['candidateVersion']==candidate['version'] and current['timeline']['sourceRef']=='sha256:'+candidate['parentMedia']
      child={'kind':'measured-shot-learning','version':candidate['version'],'sourceRef':current['timeline']['sourceRef'],'parentVersion':'project-r'+str(current['timeline']['revision']),'candidate':candidate,'acceptedExplicitly':True};saved={'parent':{'version':child['parentVersion']},'child':child,'parentProjectSha256':digest((state/'project.json').read_bytes())};target=state/'learned-versions'/(child['version']+'.json')
      if target.exists():assert read_json(target)==saved
      atomic_json(target,saved);return self.js(saved)
     if self.path=='/api/render-measured-learning':
      from role_candidates import measured
      version=data['version'];assert re.fullmatch(r'[A-Za-z0-9_-]+',version);return self.js(measured(ROOT,state,version))
     if self.path=='/api/animation-render':
      current=read_json(projectfile);assert data['revision']==current['timeline']['revision'];return self.js(render_animation(ROOT,state,data['plan'],data['revision'],current))
     if self.path=='/api/render-learning-version':
      version=data['version'];assert re.fullmatch(r'[A-Za-z0-9_-]+',version);saved=read_json(state/'learned-versions'/(version+'.json'));current=read_json(projectfile);child=saved['child'];assert child['sourceRef']==current['timeline']['sourceRef'];derived=json.loads(json.dumps(current));t=derived['timeline'];edges=[0];t['cuts']=[]
      for i,slot in enumerate(child['slots']):
       edges.append(round(slot['targetOut']*1000000))
       if i<len(child['slots'])-1:t['cuts'].append({'id':current['timeline']['cuts'][i]['id'],'detectedUs':current['timeline']['cuts'][i]['detectedUs'],'us':edges[-1]})
      t['endUs']=edges[-1];t['revision']+=1000;t['clockDomain']='template-output';derived['learnedVersion']=version;proof=render(derived);proof['learningVersion']=version;proof['parentVersion']=child['parentVersion'];atomic_json(state/'learned-render.json',proof);return self.js(proof)
     if self.path=='/api/vfx-suggestions':
      from vfx_ramp_candidate import evaluate
      current=read_json(projectfile);assert data['revision']==current['timeline']['revision']
      if not reference.exists():raise ValueError('LOCAL_REFERENCE_REQUIRED_FOR_THIS_VFX_REVIEW')
      frozen=read_json(state/'detection-frozen.json');out=evaluate(reference,[u/1e6 for u in frozen['observedCutsUs']]);out.update({'framePtsUs':read_json(originalfile)['timeline']['framePtsUs'],'enabledByDefault':False,'autoApply':False,'rawDetectionSha256':digest((state/'detection-frozen.json').read_bytes())});atomic_json(state/'vfx-suggestions.json',out);return self.js(out)
     if self.path=='/api/person-render':
      current=read_json(projectfile);assert data['revision']==current['timeline']['revision'];return self.js(render_live(ROOT,state,data['plan'],data['revision']))
     if self.path=='/api/source-entry':
      atomic_json(state/'source-entry.json',data);return self.js(data)
     if self.path=='/api/stream-frames':
      if projectfile.exists():raise ValueError('PROJECT_ALREADY_EXISTS_USE_NEW_STATE')
      frames=data['frames'];assert len(frames)>1
      rgb=[base64.b64decode(x['rgbBase64'],validate=True) for x in frames];assert all(len(x)==32*18*3 for x in rgb)
      assert all(digest(b)==f['sha256'] for b,f in zip(rgb,frames))
      absolute=[f['mediaPtsUs'] for f in frames];assert absolute==sorted(set(absolute))
      offset=absolute[0];pts=[x-offset for x in absolute];step=round(statistics.median(b-a for a,b in zip(pts,pts[1:])));end=pts[-1]+step
      spatial=detect_frames(rgb,pts);rawcuts=spatial['observedCutsUs']
      d={'algorithm':'browser readable RGB adjacent MAD experimental .15','sourceUrl':data['sourceUrl'],'actualCurrentSrc':data['actualCurrentSrc'],'clockDomain':'media-pts','sourceOffsetUs':offset,'observedCutsUs':rawcuts,'endUs':end,'frameCount':len(frames),'coverage':data['coverage'],'missedPresented':data['missedPresented'],'coverageCounters':data.get('coverageCounters'),'frozenBeforeTruthComparison':True,'inputContract':'actual browser frame bytes and media PTS; no manual cut input'}
      d.update(spatial);atomic_json(state/'analysis-pts.json',pts);(state/'analysis-frames.rgb').write_bytes(b''.join(rgb))
      atomic_json(state/'detection-frozen.json',d);atomic_json(state/'stream-frame-evidence.json',{**d,'frames':[{k:v for k,v in f.items() if k!='rgbBase64'} for f in frames]})
      entry=data['source'];entry['acquisition']={k:v for k,v in data.items() if k not in ['frames','source']};entry['acquisition']['status']='ACTUAL_BROWSER_FRAMES_READ';atomic_json(state/'source-entry.json',entry)
      edges=[0]+rawcuts+[end];baseEnd=round(float(media_info(baseline)['format']['duration'])*1e6);mats=[{'id':f'material-{i+1}','inUs':round(round(Fraction(a,1000000)*baseFps)/baseFps*1000000),'outUs':baseEnd} for i,a in enumerate(edges[:-1])]
      project={'renderFps':max(25,round(1000000/step)),'timeline':{'version':1,'sourceRef':entry.get('mediaUrl',entry['canonicalUrl']),'endUs':end,'revision':1,'clockDomain':'media-pts','cuts':[{'id':f'cut-{i+1}','detectedUs':u,'us':u} for i,u in enumerate(rawcuts)],'framePtsUs':pts},'materialsBySlot':[m['id'] for m in mats],'sourceInfo':{'mode':'authorized-stream-frames','shareTextOriginal':entry['originalShareText'],'sourceOffsetUs':offset,'playbackUrl':entry.get('mediaUrl',entry['canonicalUrl']),'originalCanonicalUrl':entry['canonicalUrl'],'verifiedWorkRef':entry['workRef'],'captureElapsedUs':None}}
      atomic_json(projectfile,project);atomic_json(originalfile,project);atomic_json(materialsfile,mats);td=state/'thumbs';td.mkdir(exist_ok=True)
      for i,(a,b) in enumerate(zip(edges,edges[1:])):
       ix=min(range(len(pts)),key=lambda n:abs(pts[n]-(a+b)//2));ppm=td/f'slot-{i+1}.ppm';ppm.write_bytes(b'P6\n32 18\n255\n'+rgb[ix]);command(['ffmpeg','-v','error','-y','-i',str(ppm),str(td/f'slot-{i+1}.jpg')])
      from source_export import record_source_binding
      try:exportAvailability=record_source_binding(state,entry,d)
      except Exception as e:
       exportAvailability={'available':False,'reason':'處理端來源不可取；來源與模板保留，請明確選擇有權本機素材填槽','firstError':type(e).__name__,'upstreamStatus':getattr(e,'code',None)};atomic_json(state/'source-access-status.json',{'mediaUrl':entry['mediaUrl'],**exportAvailability})
      return self.js({'project':project,'materials':mats,'detection':d,'frameCount':len(frames),'sourceExportAvailability':exportAvailability})
     current=read_json(projectfile);original=read_json(originalfile);t=current['timeline']
     if self.path=='/api/project':
      n=data['timeline'];o=original['timeline'];assert n['revision']==t['revision']
      assert n['sourceRef']==o['sourceRef'] and n['endUs']==o['endUs'] and n['version']==1 and n['clockDomain']=='media-pts'
      originalCuts={c['id']:c for c in o['cuts']};ids=[c['id'] for c in n['cuts']];assert len(ids)==len(set(ids))
      for c in n['cuts']:
       if c['id'] in originalCuts:assert c['detectedUs']==originalCuts[c['id']]['detectedUs']
       else:assert re.fullmatch(r'manual-[0-9a-f-]{36}',c['id']) and c['detectedUs'] is None and c.get('origin')=='manual'
      n['deletedDetectedIds']=[c['id'] for c in o['cuts'] if c['id'] not in ids]
      old={c['id']:c for c in t['cuts']};new={c['id']:c for c in n['cuts']}
      changes=[{'operation':'add' if k not in old else 'move','cutId':k,'us':c['us']} for k,c in new.items() if k not in old or c['us']!=old[k]['us']]+[{'operation':'delete','cutId':k,'us':c['us']} for k,c in old.items() if k not in new]
      n['editHistory']=t.get('editHistory',[])+[{'fromRevision':t['revision'],'changes':changes}]
      n['detectionSha256']=digest((state/'detection-frozen.json').read_bytes())
      us=[c['us'] for c in n['cuts']];assert us==sorted(set(us)) and all(0<x<n['endUs'] and x in o['framePtsUs'] for x in us)
      mats={m['id']:m for m in read_json(materialsfile)};edges=[0]+us+[n['endUs']];assert len(data['materialsBySlot'])==len(edges)-1
      for i,mid in enumerate(data['materialsBySlot']):assert edges[i+1]-edges[i]<=mats[mid]['outUs']-mats[mid]['inUs']
      assert data['sourceInfo']['mode']==original['sourceInfo']['mode'] and isinstance(data['sourceInfo']['shareTextOriginal'],str)
      n['framePtsUs']=o['framePtsUs'];n['revision']+=1
      td=state/'thumbs';td.mkdir(exist_ok=True)
      for i,(a,b) in enumerate(zip(edges,edges[1:])):
       selectedMaterial=mats[data['materialsBySlot'][i]]
       if selectedMaterial.get('kind')=='uploaded-file':command(['ffmpeg','-v','error','-y','-ss',str((selectedMaterial['inUs']+(b-a)/2)/1e6),'-i',str(state/'material-files'/selectedMaterial['fileName']),'-frames:v','1',str(td/f'slot-{i+1}.jpg')])
       elif reference.exists():command(['ffmpeg','-v','error','-y','-ss',str((a+b)/2e6),'-i',str(reference),'-frames:v','1',str(td/f'slot-{i+1}.jpg')])
       elif (state/'analysis-frames.rgb').exists():
        pts=read_json(state/'analysis-pts.json');ix=min(range(len(pts)),key=lambda j:abs(pts[j]-(a+b)//2));size=32*18*3
        with (state/'analysis-frames.rgb').open('rb') as f:f.seek(ix*size);raw=f.read(size)
        ppm=td/f'slot-{i+1}.ppm';ppm.write_bytes(b'P6\n32 18\n255\n'+raw);command(['ffmpeg','-v','error','-y','-i',str(ppm),str(td/f'slot-{i+1}.jpg')])
      atomic_json(projectfile,data);return self.js(data)
     if self.path=='/api/render':
      assert data['revision']==t['revision'];return self.js(render(current))
     return self.js({'error':'NOT_FOUND'},404)
   except Exception as e:return self.js({'error':type(e).__name__+': '+str(e)},409)
 server=ThreadingHTTPServer(('127.0.0.1',0),Handler);atomic_json(pathlib.Path(args.ready),{'origin':f'http://127.0.0.1:{server.server_port}','pid':os.getpid()});server.serve_forever()
if __name__=='__main__':main()
