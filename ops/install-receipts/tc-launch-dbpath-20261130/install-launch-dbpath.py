import pathlib as pl,json,hashlib,os,sys,subprocess as sp,shutil,tempfile,fcntl,ast,time
P=pl.Path;E=P(__file__).resolve().parent;O=E/'evidence-launch-dbpath-20261130';O.mkdir(exist_ok=True);H=P('/home/xuanjun_dev/.openclaw/workspace-developer/deliveries/claim-targets-discovery-20261130');D=H/'launch-delta-20261130';R=H.parent/'tc-portable-source-20261127/repo';sha=lambda p:hashlib.sha256(P(p).read_bytes()).hexdigest()
for l in (H/'A-SHA256SUMS.txt').read_text().splitlines():h,p=l.split(None,1);assert sha(H/p)==h
result=(D/'RESULT-COMMIT.txt').read_text().strip();parent=(D/'BASE-COMMIT.txt').read_text().strip();target='scripts/task_center_handoff_launch.py';git=lambda *a:sp.check_output(['git','-C',str(R)]+list(a));assert git('rev-parse',result+'^').decode().strip()==parent
old=git('show',parent+':'+target);new=git('show',result+':'+target);assert old.rsplit(b'native_executor=executor)'+bytes([10]),1)[0]+b'native_executor=executor,db_path=args.db)'+bytes([10])+old.rsplit(b'native_executor=executor)'+bytes([10]),1)[1]==new
real='--install' in sys.argv;lock=open('/run/xuanjun-task-center-carrier/operation.lock','rb');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
base=P('/opt/xuanjun-task-center-test/current').resolve();manifest=base/'INSTALL_MANIFEST.json';before=sha(manifest);mf=json.load(open(manifest));files=[x for x in mf['entries'] if x['type']=='file'];assert len(files)==mf['file_count'];assert (base/target).read_bytes()==old
for x in files:assert sha(base/x['path'])==x['sha256'],x['path']
assert len([p for p in base.rglob('*') if p.is_file() and p.name!='INSTALL_MANIFEST.json'])==len(files)
unit='xuanjun-task-center-test';prop=lambda k:sp.check_output(['systemctl','show',unit,'-p',k,'--value']).decode().strip();pid=prop('MainPID');argv=P('/proc/'+pid+'/cmdline').read_bytes().decode().split(chr(0));assert any(v.endswith('scripts/task_center_app.py') for v in argv);assert '--handoff-runtime-config-file' not in argv
# App does not import launch: do not restart or activate a different identity path.
app=ast.parse((base/'scripts/task_center_app.py').read_text());assert not any((isinstance(n,ast.ImportFrom) and n.module=='task_center_handoff_launch') or (isinstance(n,ast.Import) and any(a.name=='task_center_handoff_launch' for a in n.names)) for n in ast.walk(app))
assert b'task_center_handoff_launch' not in (base/'scripts/task_center_app.py').read_bytes()
writers=[]
for p in P('/proc').iterdir():
 if not p.name.isdigit() or int(p.name)==os.getpid():continue
 try:a=(p/'cmdline').read_bytes().decode().split(chr(0))[:3]
 except (OSError,UnicodeError):continue
 if any(P(v).name in ['install-claim-targets.py','install-launch-dbpath.py','install-6b8771b.py','recover-6b8771b-original.py'] for v in a):writers.append(p.name)
assert not writers,'SAME_SCOPE_WRITER_PRESENT'
ufs=[P(prop('FragmentPath'))]+[P(p) for p in prop('DropInPaths').split()]+[P(argv[argv.index(k)+1]) for k in ['--mcp-development-config-file','--mcp-dispatch-config-file']];invariants={str(p):sha(p) for p in ufs}
stage=P(tempfile.mkdtemp(prefix='.launch-dbpath-',dir=str(base.parent) if real else str(O)));sp.check_call(['cp','-a',str(base)+'/.',str(stage)]);assert len([p for p in stage.rglob('*') if p.is_file() and p.name!='INSTALL_MANIFEST.json'])==len(files)
mode=(stage/target).stat().st_mode&0o7777;os.chmod(stage/target,0o644);(stage/target).write_bytes(new);os.chmod(stage/target,mode);ast.parse(new.decode())
for x in files:
 if x['path']==target:x.update(sha256=sha(stage/target),size=len(new))
 else:assert sha(stage/x['path'])==x['sha256']
mf['launch_dbpath_overlay']={'commit':result,'parent':parent,'before_manifest_sha256':before,'path':target};os.chmod(stage/'INSTALL_MANIFEST.json',0o644);(stage/'INSTALL_MANIFEST.json').write_text(json.dumps(mf,sort_keys=True,indent=2));os.chmod(stage/'INSTALL_MANIFEST.json',0o444)
env=dict(os.environ,PYTHONPATH=str(stage/'scripts'),PYTHONDONTWRITEBYTECODE='1');sp.check_call(['/opt/tc-authority-venv/bin/python','-B','-c',"import task_center_handoff_launch as m,ast,inspect; t=ast.parse(inspect.getsource(m.development_main)); c=next(n for n in ast.walk(t) if isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id=='load_host'); assert any(k.arg=='db_path' and isinstance(k.value,ast.Attribute) and k.value.attr=='db' for k in c.keywords); print('STAGED_LAUNCH_IMPORT_DBPATH_WIRING_OK_NO_ENTRY_ACTIVATION')"],env=env)
state={'at':time.time(),'dry':not real,'commit':result,'parent':parent,'base':str(base),'path':target,'before_sha256':hashlib.sha256(old).hexdigest(),'after_sha256':sha(stage/target),'before_manifest_sha256':before,'after_manifest_sha256':sha(stage/'INSTALL_MANIFEST.json'),'file_count':len(files),'unlisted_changed':0,'mode':oct(mode),'pid':pid,'restart_needed':False,'restarted':False,'formal_enabled':False,'launch_active_in_service':False,'invariants':invariants}
if not real:(O/'dry-state.json').write_text(json.dumps(state,indent=2));print(json.dumps(state));sys.exit(0)
assert json.load(open(O/'dry-state.json'))['after_sha256']==state['after_sha256'];assert P('/opt/xuanjun-task-center-test/current').resolve()==base and sha(manifest)==before
snap=O/('before-'+str(int(time.time())));snap.mkdir(mode=0o700);shutil.copy2(base/target,snap/'task_center_handoff_launch.py');shutil.copy2(manifest,snap/'INSTALL_MANIFEST.json');(snap/'SHA256SUMS.json').write_text(json.dumps({p.name:sha(p) for p in snap.iterdir() if p.is_file()}))
release=base.parent/(str(int(time.time()))+'-tc-launch-dbpath-'+result[:7]);os.rename(stage,release);nxt=base.parent.parent/('.launch-next-'+str(os.getpid()));os.symlink(release,nxt);os.replace(nxt,'/opt/xuanjun-task-center-test/current')
try:
 assert all(sha(p)==v for p,v in invariants.items());assert prop('MainPID')==pid;assert prop('ActiveState')=='active'
 for x in files:assert sha(release/x['path'])==x['sha256']
 assert sha(release/'INSTALL_MANIFEST.json')==state['after_manifest_sha256'];state.update(release=str(release),backup=str(snap),runtime_process_cwd=str(P('/proc/'+pid+'/cwd').resolve()),loaded_launch_version='NOT_ACTIVE_DIRECT_APP_UNCHANGED')
 for p in [O/'install-state.json',E/'LAUNCH-DBPATH-install-state.json',P('/opt/xuanjun-task-center-test/launch-dbpath-install-state.json')]:p.write_text(json.dumps(state,indent=2))
 print(json.dumps(state,sort_keys=True))
except BaseException:
 os.symlink(base,nxt);os.replace(nxt,'/opt/xuanjun-task-center-test/current');raise
