import pathlib as pl,os,sys,json,hashlib,fcntl,subprocess as sp,shutil,tempfile,ast,datetime,tarfile,stat
P=pl.Path;E=P(__file__).resolve().parent;sha=lambda p:hashlib.sha256(P(p).read_bytes()).hexdigest();real='--install' in sys.argv
side=E/'INSTALL-MANIFEST-AGAINST-CURRENT.json';assert sha(side)=='221f1d7c475367a3bd1fe4e70efe7b82c1644a26f379036671e9dc809b593c4f';m=json.loads(side.read_text());archive=(E/m['archive']).resolve();assert sha(archive)==m['archive_sha256']
lock=open('/run/xuanjun-task-center-carrier/operation.lock','rb');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
base=P('/opt/xuanjun-task-center-test/current').resolve();assert str(base)==m['exact_release'];manifest=base/'INSTALL_MANIFEST.json';before=sha(manifest);mf=json.loads(manifest.read_text());files=[x for x in mf['entries'] if x['type']=='file'];assert len(files)==mf['file_count'];index={x['path']:x for x in files};assert len(index)==len(files)
for x in files:assert sha(base/x['path'])==x['sha256'],'LIVE_MANIFEST_MISMATCH:'+x['path']
assert len([x for x in base.rglob('*') if x.is_file() and x.name!='INSTALL_MANIFEST.json'])==len(files)
for x in m['files']:
 p=base/x['path']
 if x['before']['state']=='ABSENT':assert not p.exists() and x['path'] not in index
 else:assert sha(p)==x['before']['sha256']
for x in m['protected_existing_six']:assert sha(base/x['path'])==x['sha256']
unit='xuanjun-task-center-test';prop=lambda k:sp.check_output(['systemctl','show',unit,'-p',k,'--value']).decode().strip();pid=prop('MainPID');started=prop('ExecMainStartTimestamp');assert prop('ActiveState')=='active';ufs=[P(prop('FragmentPath'))]+[P(x) for x in prop('DropInPaths').split()];invariants={str(p):sha(p) for p in ufs}
# Original live process and DB stay untouched. Stage on same filesystem for real run.
stage=P(tempfile.mkdtemp(prefix='.mail-eight-',dir=str(base.parent) if real else str(E)));sp.check_call(['cp','-a',str(base)+'/.',str(stage)]);assert len([x for x in stage.rglob('*') if x.is_file() and x.name!='INSTALL_MANIFEST.json'])==len(files)
with tarfile.open(str(archive)) as t:
 for x in m['files']:
  data=t.extractfile(x['path']).read();assert len(data)==x['bytes'] and hashlib.sha256(data).hexdigest()==x['sha256'];ast.parse(data.decode());p=stage/x['path'];mode=p.stat().st_mode&0o7777 if p.exists() else 0o444
  if p.exists():os.chmod(p,0o644)
  p.write_bytes(data);os.chmod(p,mode)
  if x['path'] in index:index[x['path']].update(sha256=x['sha256'],size=len(data))
  else:
   entry={'path':x['path'],'type':'file','sha256':x['sha256'],'size':len(data)};mf['entries'].append(entry);index[x['path']]=entry
changed={x['path'] for x in m['files']};assert len(index)==len(files)+6
for x in files:
 if x['path'] not in changed:assert sha(stage/x['path'])==x['sha256']
for x in m['protected_existing_six']:assert sha(stage/x['path'])==x['sha256']
mf['file_count']=len(index);mf['email_b_closure_overlay']={'commit':m['source_runtime_commit'],'before_manifest_sha256':before,'sidecar_sha256':sha(side),'paths':sorted(changed)};os.chmod(stage/'INSTALL_MANIFEST.json',0o644);(stage/'INSTALL_MANIFEST.json').write_text(json.dumps(mf,sort_keys=True,indent=2));os.chmod(stage/'INSTALL_MANIFEST.json',0o444)
assert len([p for p in stage.rglob('*') if p.is_file() and p.name!='INSTALL_MANIFEST.json'])==len(index)
state={'at':datetime.datetime.now().astimezone().isoformat(),'dry':not real,'base':str(base),'runtime_commit':m['source_runtime_commit'],'sidecar_sha256':sha(side),'before_manifest_sha256':before,'after_manifest_sha256':sha(stage/'INSTALL_MANIFEST.json'),'file_count':len(index),'new_files':6,'replaced_files':2,'protected_six_unchanged':True,'other_files_unchanged':True,'eight_after_sha256':{x['path']:sha(stage/x['path']) for x in m['files']},'pid':pid,'start':started,'unit_hashes':invariants,'service_restarted':False,'db_or_config_touched':False,'loaded_in_live_service':False}
if not real:(E/'dry-eight.json').write_text(json.dumps(state,indent=2));print(json.dumps(state));sys.exit(0)
dry=json.loads((E/'dry-eight.json').read_text());assert dry['before_manifest_sha256']==before and dry['eight_after_sha256']==state['eight_after_sha256']
snap=E/('before-eight-'+datetime.datetime.now().strftime('%H%M%S'));snap.mkdir(mode=0o700);shutil.copy2(manifest,snap/'INSTALL_MANIFEST.json');saved={}
for x in m['files']:
 if x['before']['state']=='PRESENT':
  p=snap/x['path'];p.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(base/x['path'],p);assert sha(p)==x['before']['sha256'];saved[x['path']]=sha(p)
 else:saved[x['path']]='ABSENT'
for p in ufs:
 dst=snap/'unit'/p.name;dst.parent.mkdir(exist_ok=True);shutil.copy2(p,dst);assert sha(dst)==invariants[str(p)]
(snap/'PREIMAGE.json').write_text(json.dumps(saved,indent=2));assert sha(snap/'INSTALL_MANIFEST.json')==before
assert P('/opt/xuanjun-task-center-test/current').resolve()==base and sha(manifest)==before
release=base.parent/(datetime.datetime.now().strftime('%s')+'-tc-email-d1a7a434');os.rename(stage,release);nxt=base.parent.parent/('.mail-next-'+str(os.getpid()));sw=False
try:
 os.symlink(release,nxt);os.replace(nxt,base.parent.parent/'current');sw=True
 for x in index.values():assert sha(release/x['path'])==x['sha256']
 assert all(sha(p)==h for p,h in invariants.items());assert prop('MainPID')==pid and prop('ExecMainStartTimestamp')==started and prop('ActiveState')=='active'
 state.update(release=str(release),backup=str(snap),installed=True);(E/'install-eight.json').write_text(json.dumps(state,indent=2));print(json.dumps(state))
except BaseException:
 if sw:
  if nxt.is_symlink():nxt.unlink()
  os.symlink(base,nxt);os.replace(nxt,base.parent.parent/'current')
 raise
