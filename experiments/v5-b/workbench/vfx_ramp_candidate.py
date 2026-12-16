"""Optional advisory scene-candidate classifier. Never rewrites raw cuts or B default."""
import argparse, hashlib, json, re, subprocess
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter

def corr(x,y):
 x=x-x.mean();y=y-y.mean()
 return float((x*y).sum()/(1e-6+np.sqrt((x*x).sum()*(y*y).sum())))
def metrics(f,i,fps):
 if not 0<i<len(f)-2: return None
 a,b,c,d=f[i-1:i+3]
 raw=np.diff(f[i-1:i+3],axis=0)
 signs=np.sign(np.median(raw[0]))
 if signs==0:return None
 diff=raw*signs
 med=np.median(diff,axis=(1,2))
 flow=np.mean((diff[0]>7)&(diff[1]>7))
 highpass=lambda p:p-gaussian_filter(p,3)
 h0,h1,h2=map(highpass,(a,b,c));r01=[];r12=[]
 H,W=a.shape
 for yy in np.linspace(0,H-40,3,dtype=int):
   for xx in np.linspace(0,W-52,4,dtype=int):
     s=slice(yy,yy+40),slice(xx,xx+52)
     r01.append(corr(h0[s],h1[s]));r12.append(corr(h1[s],h2[s]))
 return dict(med=med.round(1).tolist(),samePolarityOverlap=round(float(flow),3),highpassMax=round(max(r01),3),highpassMedian=round(float(np.median(r01)),3),highpassNextMedian=round(float(np.median(r12)),3), slopeCoLinear=[round(corr(diff[0],diff[1]),3),round(corr(diff[1],diff[2]),3)],
             candidate=bool(min(med)>=10 and flow>=.40 and max(r01)>=.46 and np.median(r01)>=.18 and np.median(r12)>=.55 and max(abs(corr(diff[0],diff[1])),abs(corr(diff[1],diff[2])))<=.7))

def ff(args):
 return subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True,timeout=180)

def decode(source):
 raw=ff(['ffmpeg','-v','error','-i',str(source),'-vf','scale=128:72','-pix_fmt','gray','-fps_mode','passthrough','-f','rawvideo','-']).stdout
 return np.frombuffer(raw,np.uint8).reshape(-1,72,128)

def raw_pts(source):
 r=ff(['ffmpeg','-hide_banner','-i',str(source),'-vf',"select='gt(scene,0.15)',showinfo",'-an','-f','null','-'])
 return [float(x) for x in re.findall(rb'pts_time:([-\d.]+)',r.stderr)]

def map_pts(source,pts,n):
 raw=ff(['ffprobe','-v','error','-select_streams','v:0','-show_frames','-show_entries','frame=best_effort_timestamp_time','-of','json',str(source)])
 seek=np.array([float(x['best_effort_timestamp_time']) for x in json.loads(raw.stdout)['frames']])
 if len(seek)!=n or np.any(np.diff(seek)<0): raise RuntimeError("FRAME_PTS_MISMATCH")
 frames=[]
 for p in pts:
  idx=int(np.argmin(np.abs(seek-p)))
  if abs(seek[idx]-p)>.002: raise RuntimeError("CANDIDATE_PTS_NOT_FOUND")
  frames.append(idx)
 return frames

def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as fp:
  for b in iter(lambda:fp.read(1024*1024),b''):h.update(b)
 return h.hexdigest()

def evaluate(source,cut_seconds=None,truth=None):
 f=decode(source)
 pts=raw_pts(source) if cut_seconds is None else cut_seconds
 frames=map_pts(source,pts,len(f))
 rows=[]
 for i,p in zip(frames,pts):
  # Four frames, convert only this slice to preserve signed luma delta.
  row=metrics(f[i-1:i+3].astype('float32'),1,None) if 0<i<len(f)-2 else None
  rows.append({'frame':i,'rawMediaPts':p,'metrics':row,'advisory':'LIKELY_SAME_SHOT_VFX_RAMP' if row and row['candidate'] else 'KEEP'})
 proposed=[r['frame'] for r in rows if r['advisory']=='KEEP']
 return {'source':str(source),'sha256':sha(source),'decodedFrames':len(f),'rawCuts':frames,'proposedCuts':proposed,'rows':rows,'precisionRecall':None if truth is None else {'tp':len(set(truth)&set(proposed)),'fp':sorted(set(proposed)-set(truth)),'fn':sorted(set(truth)-set(proposed))}}

def main():
 ap=argparse.ArgumentParser(description=__doc__)
 ap.add_argument('source',type=Path)
 ap.add_argument('--frozen',type=Path)
 ap.add_argument('--truth',type=Path)
 a=ap.parse_args()
 cuts=None if a.frozen is None else [t/1e6 for t in json.loads(a.frozen.read_text())['observedCutsUs']]
 truth=None if a.truth is None else json.loads(a.truth.read_text())
 if isinstance(truth,dict): truth=truth.get('truthFrames',truth.get('annotation',{}).get('truthFrames'))
 result=evaluate(a.source,cuts,truth)
 print(json.dumps(result,ensure_ascii=False,indent=2))
if __name__=='__main__':main()
