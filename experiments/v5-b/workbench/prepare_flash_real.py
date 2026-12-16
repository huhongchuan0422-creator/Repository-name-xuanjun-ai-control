import pathlib,json,shutil,hashlib,subprocess
from flash_candidate import analyze_media
from server import atomic_json
R=pathlib.Path(__file__).resolve().parent;state=R/'next-test-output/real-flash';state.mkdir(parents=True,exist_ok=True)
b=R/'flash-real-baseline';project=json.loads((b/'original.json').read_text());raw=json.loads((b/'detection-frozen.json').read_text());source=R/'real-assets/reference.mp4';assert hashlib.sha256(source.read_bytes()).hexdigest()==raw['sourceSha256']
# Replay only new optional classifier against preserved raw baseline; never rerun scene.
flash=analyze_media(source,project['timeline']['framePtsUs'],raw['observedCutsUs']);flash['optedIn']=True;atomic_json(state/'flash-candidate.json',flash)
keep=set(flash['proposedCutsUs']);old=project['timeline']['cuts'];mapping=project['materialsBySlot'];project['materialsBySlot']=[mapping[0]]+[mapping[i+1] for i,c in enumerate(old) if c['us'] in keep];project['timeline']['cuts']=[c for c in old if c['us'] in keep];atomic_json(state/'project.json',project);atomic_json(state/'original.json',project)
shutil.copyfile(b/'materials.json',state/'materials.json');shutil.copyfile(b/'detection-frozen.json',state/'detection-frozen.json')
pts=project['timeline']['framePtsUs'];actual=[pts.index(x) for x in flash['proposedCutsUs']];truth=[222,372,458,588,652,784,832,923,958,997,1162,1226,1454,1552,1906]
result={'baselineSceneRerun':False,'newClassifierOnly':True,'rawFrames':[pts.index(x) for x in raw['observedCutsUs']],'candidateFrames':actual,'truthFrames':truth,'falsePositives':sorted(set(actual)-set(truth)),'falseNegatives':sorted(set(truth)-set(actual)),'truePositives':len(set(actual)&set(truth)),'defaultRemainsOff':True,'flash':flash}
atomic_json(state/'new-classifier-comparison.json',result);print(json.dumps(result))

shutil.copyfile(source,state/'reference.mp4');(state/'thumbs').mkdir(exist_ok=True)
edges=[0]+[c['us'] for c in project['timeline']['cuts']]+[project['timeline']['endUs']]
for i,(a,b) in enumerate(zip(edges,edges[1:])):subprocess.run(['ffmpeg','-v','error','-y','-ss',str((a+b)/2e6),'-i',str(source),'-frames:v','1',str(state/'thumbs'/f'slot-{i+1}.jpg')],check=True,capture_output=True)
