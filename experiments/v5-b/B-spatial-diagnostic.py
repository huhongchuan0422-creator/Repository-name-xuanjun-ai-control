"""Read-only advisory diagnostics; never edits a cut or consumes annotations."""
import sys,json,subprocess,math,hashlib
from pathlib import Path
sys.path.insert(0,str(Path(__file__).parent/'workbench'))
from flash_v2 import affine
W,H=64,36
def compare(a,b):
 best=None
 for dy in [-1,0,1]:
  for dx in [-1,0,1]:
   x=[];y=[];edges=[]
   for v in range(1,H-2):
    for u in range(1,W-2):
     k=v*W+u;l=(v+dy)*W+u+dx;x.append(a[k]);y.append(b[l]);edges.append((a[k+1]-a[k],a[k+W]-a[k],b[l+1]-b[l],b[l+W]-b[l]))
   gain,offset=affine(x,y);res=[q-gain*p-offset for p,q in zip(x,y)]
   trimmed=sorted(abs(r) for r in res)[:int(len(res)*.75)]
   score=sum(trimmed)/len(trimmed)
   dot=sum(p*r+q*s for p,q,r,s in edges);xx=sum(p*p+q*q for p,q,r,s in edges);yy=sum(r*r+s*s for p,q,r,s in edges)
   tiles=[]
   for row in range(0,H,6):
    for col in range(0,W,8):
     vals=[b[v*W+u]-a[v*W+u] for v in range(row,min(row+6,H)) for u in range(col,min(col+8,W))];tiles.append(sorted(vals)[len(vals)//2])
   m={'shiftPixels':[dx,dy],'trimmedResidualMAE':score,'edgeCosine':dot/max(math.sqrt(xx*yy),1),'gain':gain,'offset':offset,'negativeResidualFraction':sum(r< -12 for r in res)/len(res),'localMedianLumaRange':[min(tiles),max(tiles)]}
   if best is None or score<best['trimmedResidualMAE']:best=m
 return best
source=Path(sys.argv[1]);start=float(sys.argv[2]);duration=float(sys.argv[3]);out=Path(sys.argv[4])
cmd=['ffmpeg','-v','info','-ss',str(start),'-i',str(source),'-t',str(duration),'-an','-vf',"select=gt(scene\\,0.15),showinfo",'-f','null','-']
# Fresh unannotated source only uses detector; existing target consumes frozen machine output supplied separately.
if len(sys.argv)>5:
 cuts=json.loads(Path(sys.argv[5]).read_text())
else:
 import re
 r=subprocess.run(cmd,capture_output=True,timeout=180)
 if r.returncode:raise RuntimeError(r.stderr.decode()[-1500:])
 cuts=[round(float(t)*24) for t in re.findall(r'pts_time:([0-9.]+)',r.stderr.decode())]
r=subprocess.run(['ffmpeg','-v','error','-ss',str(start),'-i',str(source),'-t',str(duration),'-vf',f'scale={W}:{H}','-pix_fmt','gray','-f','rawvideo','-'],capture_output=True,timeout=180,check=True)
n=W*H;frames=[r.stdout[i:i+n] for i in range(0,len(r.stdout),n)]
rows=[]
for i in cuts:
 if i<1 or i+2>=len(frames):continue
 rows.append({'frame':i,'beforeToCurrent':compare(frames[i-1],frames[i]),'currentToNext':compare(frames[i],frames[i+1]),'currentToNext2':compare(frames[i],frames[i+2]),'decision':'KEEP_DIAGNOSTIC_ONLY'})
report={'source':source.name,'sourceSha256':hashlib.sha256(source.read_bytes()).hexdigest(),'startSeconds':start,'durationSeconds':duration,'frameCount':len(frames),'detectorThresholdExperimental':.15,'frozenAutoCutFrames':cuts,'annotationInput':False,'enabledByDefault':False,'autoApply':False,'repairAcceptance':'NOT_PROVEN','evidence':rows}
out.write_text(json.dumps(report,indent=2));print(json.dumps({'output':str(out),'frames':len(frames),'cuts':cuts,'sha256':hashlib.sha256(out.read_bytes()).hexdigest()}))
