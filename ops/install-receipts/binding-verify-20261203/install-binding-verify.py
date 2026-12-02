import pathlib as pl,json,hashlib,os,sys,subprocess as sp,shutil,tempfile,fcntl,ast,time
P=pl.Path;E=P(__file__).resolve().parent;O=E/'evidence-binding-verify-20261203';O.mkdir(exist_ok=True);H=P('/home/xuanjun_dev/.openclaw/workspace-developer/deliveries/formal-identity-port-20261130');D=H/'backup-20261203';R=H.parent/'tc-portable-source-20261127/repo';sha=lambda p:hashlib.sha256(P(p).read_bytes()).hexdigest()
for l in (D/'A-SHA256SUMS.txt').read_text().splitlines():h,p=l.split(None,1);assert sha(D/p)==h
result='d3d5c690f7b4466e4061b7da05597a40b6cedeb9';target='scripts/host_principal_bindings.py';git=lambda *a:sp.check_output(['git','-C',str(R)]+list(a));parent=git('rev-parse',result+'^').decode().strip()
old=git('show',parent+':'+target);new=git('show',result+':'+target);assert new==(D/'runtime/host_principal_bindings.py').read_bytes();same=lambda raw:[ast.dump(n,include_attributes=False) for n in ast.parse(raw.decode()).body if not (isinstance(n,ast.FunctionDef) and n.name=='main')];assert same(old)==same(new)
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
 if any(P(v).name in ['install-claim-targets.py','install-binding-verify.py','install-formal-port.py','install-launch-dbpath.py','install-runpack2.py','install-6b8771b.py','recover-6b8771b-original.py'] for v in a):writers.append(p.name)
assert not writers,'SAME_SCOPE_WRITER_PRESENT'
ufs=[P(prop('FragmentPath'))]+[P(p) for p in prop('DropInPaths').split()]+[P(argv[argv.index(k)+1]) for k in ['--mcp-development-config-file','--mcp-dispatch-config-file']];invariants={str(p):sha(p) for p in ufs}
stage=P(tempfile.mkdtemp(prefix='.binding-verify-',dir=str(base.parent) if real else str(O)));sp.check_call(['cp','-a',str(base)+'/.',str(stage)]);assert len([p for p in stage.rglob('*') if p.is_file() and p.name!='INSTALL_MANIFEST.json'])==len(files)
mode=(stage/target).stat().st_mode&0o7777;os.chmod(stage/target,0o644);(stage/target).write_bytes(new);os.chmod(stage/target,mode);ast.parse(new.decode())
for x in files:
 if x['path']==target:x.update(sha256=sha(stage/target),size=len(new))
 else:assert sha(stage/x['path'])==x['sha256']
mf['binding_verify_overlay']={'commit':result,'parent':parent,'before_manifest_sha256':before,'path':target};os.chmod(stage/'INSTALL_MANIFEST.json',0o644);(stage/'INSTALL_MANIFEST.json').write_text(json.dumps(mf,sort_keys=True,indent=2));os.chmod(stage/'INSTALL_MANIFEST.json',0o444)
env=dict(os.environ,PYTHONPATH=str(stage/'scripts'),PYTHONDONTWRITEBYTECODE='1');sp.check_call(['/opt/tc-authority-venv/bin/python','-B','-c',"import host_principal_bindings as m,inspect; assert 'verify_principal_binding(value, anchor, fp, x.task_id)' in inspect.getsource(m.main);print('CLI_VERIFY_IMPORT_OK_NO_SIGNATURE_OR_LOGIN')"],env=env)
state={'at':time.time(),'dry':not real,'commit':result,'parent':parent,'base':str(base),'path':target,'before_sha256':hashlib.sha256(old).hexdigest(),'after_sha256':sha(stage/target),'before_manifest_sha256':before,'after_manifest_sha256':sha(stage/'INSTALL_MANIFEST.json'),'file_count':len(files),'unlisted_changed':0,'mode':oct(mode),'pid':pid,'restart_needed':False,'restarted':False,'formal_enabled':False,'launch_active_in_service':False,'invariants':invariants}
if not real:(O/'dry-state.json').write_text(json.dumps(state,indent=2));print(json.dumps(state));sys.exit(0)
assert json.load(open(O/'dry-state.json'))['after_sha256']==state['after_sha256'];assert P('/opt/xuanjun-task-center-test/current').resolve()==base and sha(manifest)==before
snap=O/('before-'+str(int(time.time())));snap.mkdir(mode=0o700);shutil.copy2(base/target,snap/'host_principal_bindings.py');shutil.copy2(manifest,snap/'INSTALL_MANIFEST.json');(snap/'SHA256SUMS.json').write_text(json.dumps({p.name:sha(p) for p in snap.iterdir() if p.is_file()}))
release=base.parent/(str(int(time.time()))+'-tc-binding-verify-'+result[:7]);os.rename(stage,release);nxt=base.parent.parent/('.binding-next-'+str(os.getpid()));os.symlink(release,nxt);os.replace(nxt,'/opt/xuanjun-task-center-test/current')
try:
 assert all(sha(p)==v for p,v in invariants.items());assert prop('MainPID')==pid;assert prop('ActiveState')=='active'
 for x in files:assert sha(release/x['path'])==x['sha256']
 assert sha(release/'INSTALL_MANIFEST.json')==state['after_manifest_sha256'];state.update(release=str(release),backup=str(snap),runtime_process_cwd=str(P('/proc/'+pid+'/cwd').resolve()),loaded_launch_version='NOT_ACTIVE_DIRECT_APP_UNCHANGED')
 for p in [O/'install-state.json',E/'BINDING-VERIFY-install-state.json',P('/opt/xuanjun-task-center-test/binding-verify-install-state.json')]:p.write_text(json.dumps(state,indent=2))
 print(json.dumps(state,sort_keys=True))
except BaseException:
 os.symlink(base,nxt);os.replace(nxt,'/opt/xuanjun-task-center-test/current');raise
