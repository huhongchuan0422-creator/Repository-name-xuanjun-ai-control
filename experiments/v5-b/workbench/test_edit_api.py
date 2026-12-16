import subprocess,sys,json,tempfile,time,urllib.request,urllib.error,shutil
from pathlib import Path
root=Path(__file__).resolve().parent
with tempfile.TemporaryDirectory(prefix='b-edit-api-') as td:
 state=Path(td);shutil.copytree(root/'resume-biscuit-fixed-state',state,dirs_exist_ok=True);ready=state/'ready.json';ready.unlink(missing_ok=True)
 p=subprocess.Popen([sys.executable,str(root/'long_server.py'),'--assets',str(root/'long-assets'),'--state',str(state),'--ready',str(ready)],stderr=subprocess.PIPE)
 try:
  for _ in range(100):
   if ready.exists():break
   if p.poll() is not None:raise RuntimeError(p.stderr.read().decode())
   time.sleep(.05)
  origin=json.loads(ready.read_text())['origin'];project=json.loads((state/'project.json').read_text());frozen=(state/'detection-frozen.json').read_bytes();original=(state/'original.json').read_bytes();t=project['timeline'];u=min(t['framePtsUs'],key=lambda v:abs(v-17458333));t['cuts'].append({'id':'manual-12345678-1234-1234-1234-123456789abc','detectedUs':None,'us':u,'origin':'manual'});t['cuts'].sort(key=lambda c:c['us']);project['materialsBySlot'].insert(2,project['materialsBySlot'][1])
  def post(v):return urllib.request.urlopen(urllib.request.Request(origin+'/api/project',data=json.dumps(v).encode(),headers={'Content-Type':'application/json','Origin':origin}))
  v=json.load(post(project));assert len(v['timeline']['cuts'])==6 and len(v['materialsBySlot'])==7
  assert (state/'detection-frozen.json').read_bytes()==frozen and (state/'original.json').read_bytes()==original
  try:post(project);raise AssertionError('stale accepted')
  except urllib.error.HTTPError as e:assert e.code==409
  v['timeline']['cuts']=[c for c in v['timeline']['cuts'] if c['origin']=='manual'] if all('origin' in c for c in v['timeline']['cuts']) else [c for c in v['timeline']['cuts'] if c['id'].startswith('manual-')]
  v['materialsBySlot']=v['materialsBySlot'][:2];v=json.load(post(v));assert len(v['timeline']['cuts'])==1
  print(json.dumps({'manualAddStatus':200,'manualDeleteStatus':200,'staleRevisionStatus':409,'unchangedEvidence':True,'snapUs':u}))
 finally:p.terminate();p.wait(timeout=10)
