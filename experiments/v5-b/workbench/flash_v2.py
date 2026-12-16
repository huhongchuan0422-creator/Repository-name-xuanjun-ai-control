"""Advisory exposure/overlay candidate: no timestamp exceptions, minimum shot length or auto-apply."""
import math,subprocess,bisect
W,H=64,36

def affine(x,y):
 ids=list(range(len(x)))
 def fit(ids):
  mx=sum(x[i] for i in ids)/len(ids);my=sum(y[i] for i in ids)/len(ids);var=sum((x[i]-mx)**2 for i in ids)
  a=sum((x[i]-mx)*(y[i]-my) for i in ids)/max(var,1);return a,my-a*mx
 a,b=fit(ids)
 for _ in range(2):
  ids=sorted(ids,key=lambda i:abs(y[i]-a*x[i]-b))[:max(20,int(len(x)*.85))];a,b=fit(ids)
 return a,b

def compare(x,y):
 a,b=affine(x,y);res=[y[i]-a*x[i]-b for i in range(len(x))]
 overlay={i for i,v in enumerate(res) if v>18};negative=sum(v< -12 for v in res)/len(x)
 dot=xx=yy=0;count=0
 for j in range(H-1):
  for i in range(W-1):
   k=j*W+i;inds=[k,k+1,k+W]
   if any(n in overlay for n in inds):continue
   dx,dy=x[k+1]-x[k],x[k+W]-x[k];ex,ey=y[k+1]-y[k],y[k+W]-y[k]
   dot+=dx*ex+dy*ey;xx+=dx*dx+dy*dy;yy+=ex*ex+ey*ey;count+=1
 cosine=dot/max(math.sqrt(xx*yy),1);support=count/((H-1)*(W-1));rmse=math.sqrt(sum(min(abs(v),40)**2 for i,v in enumerate(res) if i not in overlay)/max(1,len(x)-len(overlay)))
 jump=sum(y)/len(y)-sum(x)/len(x)
 return {'gain':a,'offset':b,'positiveOverlayFraction':len(overlay)/len(x),'negativeResidualFraction':negative,'backgroundEdgeCosine':cosine,'backgroundSupport':support,'photometricRmse':rmse,'meanLumaJump':jump,'overlayResidualMean':sum(res[i] for i in overlay)/max(1,len(overlay))}

def strength(a,b):
 changes=sorted((y-x for x,y in zip(a,b)),reverse=True);n=max(1,len(a)//50)
 return max(abs(sum(b)/len(b)-sum(a)/len(a)),sum(changes[:n])/n)

def classify(frames,cutframes):
 proposed=[];rows=[]
 for i in cutframes:
  if not 0<i<len(frames):continue
  m=compare(frames[i-1],frames[i]);before=sum(frames[i-1])/len(frames[i-1]);after=sum(frames[i])/len(frames[i]);near=[]
  for j in [i-2,i,i+1]:
   if 0<=j<len(frames)-1:near.append(strength(frames[j],frames[j+1]))
  neighbor=max(near or [0]);abrupt=strength(frames[i-1],frames[i])>max(20,3*neighbor)
  geometry=m['backgroundEdgeCosine']>.995 and m['backgroundSupport']>.88 and m['photometricRmse']<5 and m['negativeResidualFraction']<.015
  exposure=((m['offset']>25 or m['gain']>1.35) and m['meanLumaJump']>12) or (m['positiveOverlayFraction']>.015 and m['overlayResidualMean']>40)
  suggestion=geometry and exposure and abrupt
  rows.append({'frame':i,**m,'abruptVsNeighbors':abrupt,'decision':'SUGGEST_EXPOSURE_NOT_CUT' if suggestion else 'KEEP_UNCERTAIN_OR_GEOMETRY_CHANGE'})
  if not suggestion:proposed.append(i)
 return {'version':'geometry-exposure-v2-advisory','rawCutFrames':list(cutframes),'proposedCutFrames':proposed,'evidence':rows,'enabledByDefault':False,'autoApply':False,'scope':'Normalized background edges plus affine brightness/local positive overlay; uncertain or gradual change retained'}

def media_frames(source):
 p=subprocess.run(['ffmpeg','-v','error','-i',str(source),'-vf',f'scale={W}:{H}','-pix_fmt','gray','-f','rawvideo','-'],capture_output=True,timeout=240)
 if p.returncode:raise RuntimeError(p.stderr.decode()[-1000:])
 n=W*H;return [list(p.stdout[i:i+n]) for i in range(0,len(p.stdout),n)]
