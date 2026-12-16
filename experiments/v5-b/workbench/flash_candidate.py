"""Optional evidence-based photometric flash candidate; raw detections never overwritten."""
import math,subprocess,bisect
W,H=32,18

def _stats(rgb):
 px=[tuple(rgb[i:i+3]) for i in range(0,len(rgb),3)]
 lum=[.2126*r+.7152*g+.0722*b for r,g,b in px];mean=sum(lum)/len(lum);sd=math.sqrt(sum((x-mean)**2 for x in lum)/len(lum))
 shape=[(x-mean)/max(sd,1) for x in lum]
 chroma=[((r-g)/max(r+g+b,1),(b-g)/max(r+g+b,1)) for r,g,b in px]
 return mean,sd,shape,chroma

def _same(a,b):
 # Flat/clipped frames provide no geometry evidence; abstain instead of merging.
 if min(a[1],b[1])<6:return False
 shape=math.sqrt(sum((x-y)**2 for x,y in zip(a[2],b[2]))/len(a[2]))
 chroma=sum(abs(x-u)+abs(y-v) for (x,y),(u,v) in zip(a[3],b[3]))/len(a[3])
 return shape<.14 and chroma<.12

def classify_frames(frames,cut_frames,lookahead_frames=8,luma_jump=60):
 stats=[_stats(f) for f in frames];cuts=sorted(set(cut_frames));candidates=[];removed=set()
 for a in cuts:
  if a<2:continue
  before=stats[a-1]
  returns_to=[b for b in range(a+1,min(a+lookahead_frames+1,len(stats)-1)) if _same(before,stats[b]) and abs(before[0]-stats[b][0])<12 and _same(stats[b],stats[b+1])]
  if not returns_to:
   candidates.append({'entryFrame':a,'decision':'KEEP_NO_STABLE_RETURN'});continue
  b=returns_to[0]
  pre,post=stats[a-1],stats[b]
  stable=_same(stats[a-2],pre) and _same(post,stats[b+1]) and abs(stats[a-2][0]-pre[0])<8 and abs(post[0]-stats[b+1][0])<8
  returns=_same(pre,post) and abs(pre[0]-post[0])<12
  interior=stats[a:b];jump=all(x[0]-max(pre[0],post[0])>=luma_jump for x in interior)
  geometry=all(_same(pre,x) for x in interior)
  confirmed=stable and returns and jump and geometry
  evidence={'entryFrame':a,'returnFrame':b,'prePostStable':stable,'returnsToSameGeometry':returns,'positiveLumaTransient':jump,'flashGeometryConsistent':geometry,'decision':'OPTIONAL_FLASH_PAIR' if confirmed else 'KEEP_UNCERTAIN_OR_REAL_CUT','meanLumaBefore':pre[0],'meanLumaInside':[x[0] for x in interior],'meanLumaAfter':post[0]}
  candidates.append(evidence)
  if confirmed:removed.update(x for x in [a,b] if x in cuts)
 return {'rawCutFrames':cuts,'proposedCutFrames':[x for x in cuts if x not in removed],'removedOnlyIfOptedIn':sorted(removed),'candidates':candidates,'enabledByDefault':False,'policy':'No minimum shot length; geometry+stable return+positive luma transient required; abstain without evidence','experimentalParameters':{'lookaheadFrames':lookahead_frames,'lumaJump':luma_jump}}

def analyze_media(source,pts,cuts_us):
 p=subprocess.run(['ffmpeg','-v','error','-i',str(source),'-vf',f'scale={W}:{H}','-pix_fmt','rgb24','-f','rawvideo','-'],capture_output=True,timeout=240)
 if p.returncode:raise RuntimeError(p.stderr.decode()[-1000:])
 size=W*H*3;frames=[p.stdout[i:i+size] for i in range(0,len(p.stdout),size)];assert len(frames)==len(pts)
 indexes=[bisect.bisect_left(pts,x) for x in cuts_us];out=classify_frames(frames,indexes)
 out['rawCutsUs']=list(cuts_us);out['proposedCutsUs']=[pts[i] for i in out['proposedCutFrames']]
 return out
