import pathlib,json,hashlib,subprocess,bisect
from flash_v2 import W,H,classify,media_frames
R=pathlib.Path(__file__).resolve().parent;out=R/'v2-output';out.mkdir(exist_ok=True)
def image(shift=0,offset=0):return [min(255,30+(((x+shift)*3+y*5)%100)+(40 if (x+shift)%W<18 and 6<y<24 else 0)+offset) for y in range(H) for x in range(W)]
a=image();bright=image(offset=70);b=image(shift=9);overlay=list(a)
for y in range(8,16):
 for x in range(25,33):overlay[y*W+x]=min(255,overlay[y*W+x]+100)
fade=[[round(x*(1-t/10)+y*t/10) for x,y in zip(a,b)] for t in range(1,10)]
cases=[('persistent-exposure',[a]*5+[bright]*5,[5],[]),('positive-local-overlay',[a]*5+[overlay]*5,[5],[]),('one-frame-real-jump',[a]*5+[b]+[a]*5,[5,6],[5,6]),('two-frame-real-jump',[a]*5+[b]*2+[a]*5,[5,7],[5,7]),('explicit-dissolve',[a]*5+fade+[b]*5,list(range(5,15)),list(range(5,15)))]
rows=[]
for name,frames,cuts,expected in cases:
 p=out/(name+'.mp4');subprocess.run(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','gray','-s',f'{W}x{H}','-r','24','-i','-','-c:v','libx264','-threads','2','-crf','8','-pix_fmt','yuv420p',str(p)],input=bytes(v for f in frames for v in f),capture_output=True,check=True)
 result=classify(media_frames(p),cuts);rows.append({'name':name,'expected':expected,'result':result,'status':'PASS' if result['proposedCutFrames']==expected else 'FAIL','sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
b=R/'flash-real-baseline';project=json.loads((b/'original.json').read_text());raw=json.loads((b/'detection-frozen.json').read_text());pts=project['timeline']['framePtsUs'];indices=[bisect.bisect_left(pts,x) for x in raw['observedCutsUs']];frames=media_frames(R/'real-assets/reference.mp4');actual=classify(frames,indices);truth=[222,372,458,588,652,784,832,923,958,997,1162,1226,1454,1552,1906];fp=sorted(set(actual['proposedCutFrames'])-set(truth));fn=sorted(set(truth)-set(actual['proposedCutFrames']));success=not fp and not fn and all(r['status']=='PASS' for r in rows)
report={'scope':'New v2 classifier only; frozen raw baseline not recomputed','controls':rows,'real':actual,'falsePositives':fp,'falseNegatives':fn,'truePositives':len(set(actual['proposedCutFrames'])&set(truth)),'status':'PASS' if success else 'FAIL','defaultUnchanged':True,'autoApplied':False}
(out/'v2-evidence.json').write_text(json.dumps(report,indent=2));print(json.dumps(report));raise SystemExit(0 if success else 1)
