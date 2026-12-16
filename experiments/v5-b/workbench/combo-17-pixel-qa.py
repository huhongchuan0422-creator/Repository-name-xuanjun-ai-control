"""Decode-only source discrimination for the one new render; no generation or detector."""
import json,subprocess,math,sys,hashlib
from pathlib import Path
state=Path(sys.argv[1]);p=json.loads((state/'project.json').read_text());r=json.loads((state/'latest-output.json').read_text());mats={m['id']:m for m in json.loads((state/'materials.json').read_text())};out=state/r['output']['url'].lstrip('/')
assert hashlib.sha256(out.read_bytes()).hexdigest()==r['output']['sha256']
def frame(path,n):
 a=['ffmpeg','-v','error','-i',str(path),'-vf',f'select=eq(n\\,{n}),scale=128:72','-frames:v','1','-fps_mode','passthrough','-pix_fmt','gray','-f','rawvideo','-']
 raw=subprocess.run(a,check=True,capture_output=True,timeout=180).stdout;assert len(raw)==128*72;return list(raw)
def corr(a,b):
 x=sum(a)/len(a);y=sum(b)/len(b);return sum((v-x)*(w-y) for v,w in zip(a,b))/max(1e-9,math.sqrt(sum((v-x)**2 for v in a)*sum((w-y)**2 for w in b)))
rows=[]
for i in [0,1,16]:
 s=r['slots'][i];n=(s['outputFrameIn']+s['outputFrameOut'])//2;sourceFrame=round(s['sourceInUs']/1000000*25)+n-s['outputFrameIn'];m=mats[s['materialId']];rightPath=state/'material-files'/m['fileName'];wrong=next(m for m in mats.values() if m.get('kind')=='uploaded-file' and m['sha256']!=s['sourceSha256']);a=frame(out,n);b=frame(rightPath,sourceFrame);c=frame(state/'material-files'/wrong['fileName'],sourceFrame);mae=sum(abs(x-y) for x,y in zip(a,b))/len(a);bad=sum(abs(x-y) for x,y in zip(a,c))/len(a);right=corr(a,b);other=corr(a,c);assert mae<5 and bad>mae+5 and right>.9 and other<.6,(i,mae,bad,right,other);rows.append({'slot':i+1,'outputFrame':n,'sourceFrame':sourceFrame,'sourceSha256':s['sourceSha256'],'correctSourceMAE':mae,'wrongSourceMAE':bad,'correctSourceCorrelation':right,'wrongSourceCorrelation':other})
(state/'pixel-qa.json').write_text(json.dumps({'scope':'Actual decoded output frames vs correct and wrong uploaded files, including unsaved final-slot edit','rows':rows},indent=2))
