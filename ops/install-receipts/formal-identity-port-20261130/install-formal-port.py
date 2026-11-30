import pathlib as pl,subprocess as sp,os,json,hashlib,ast,fcntl,tempfile,shutil,time,tarfile
P=pl.Path;E=P(__file__).resolve().parent;O=E/'evidence-formal-port-20261130';O.mkdir(exist_ok=True);D=P('/home/xuanjun_dev/.openclaw/workspace-developer/deliveries/formal-identity-port-20261130');R=D.parent/'tc-portable-source-20261127/repo';sha=lambda p:hashlib.sha256(P(p).read_bytes()).hexdigest();git=lambda *a:sp.check_output(['git','-C',str(R)]+list(a))
for l in (D/'A-SHA256SUMS.txt').read_text().splitlines():h,p=l.split(None,1);assert sha(D/p)==h
result=(D/'RESULT-COMMIT.txt').read_text().strip();parent=(D/'BASE-COMMIT.txt').read_text().strip();assert git('rev-parse',result+'^').decode().strip()==parent;merge=json.load(open(E/'FORMAL-PORT-merge.json'));assert merge['code_equals_author_result'] and merge['ops_preserved']
mod='scripts/task_center_provenance_source.py';add='scripts/task_center_development_identity_entry.py';paths=[mod,add];payload={p:git('show',result+':'+p) for p in paths}
with tarfile.open(D/'formal-identity-runtime-4d9eba5.tar.gz','r:gz') as t:
 files=[m for m in t.getmembers() if m.isfile()];assert {m.name.removeprefix('./') for m in files}==set(paths)
 for m in files:assert t.extractfile(m).read()==payload[m.name.removeprefix('./')]
real='--install' in __import__('sys').argv;lock=open('/run/xuanjun-task-center-carrier/operation.lock','rb');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB);base=P('/opt/xuanjun-task-center-test/current').resolve();mf=json.load(open(base/'INSTALL_MANIFEST.json'));before=sha(base/'INSTALL_MANIFEST.json');files=[v for v in mf['entries'] if v['type']=='file'];assert len(files)==mf['file_count'];assert (base/mod).read_bytes()==git('show',parent+':'+mod);assert not (base/add).exists() and add not in [v['path'] for v in mf['entries']]
for v in files:assert sha(base/v['path'])==v['sha256'],v['path']
assert len([p for p in base.rglob('*') if p.is_file() and p.name!='INSTALL_MANIFEST.json'])==len(files)
unit='xuanjun-task-center-test';prop=lambda k:sp.check_output(['systemctl','show',unit,'-p',k,'--value']).decode().strip();pid=prop('MainPID');argv=P('/proc/'+pid+'/cmdline').read_bytes().decode().split(chr(0));assert any(v.endswith('scripts/task_center_app.py') for v in argv) and '--test-identity-file' in argv
for d in P('/proc').iterdir():
 if not d.name.isdigit() or int(d.name)==os.getpid():continue
 try:a=(d/'cmdline').read_bytes().decode().split(chr(0))[:3]
 except (OSError,UnicodeError):continue
 assert not any(P(v).name in ['install-formal-port.py','install-launch-dbpath.py','install-claim-targets.py','install-runpack2.py'] for v in a),'SAME_SCOPE_WRITER_PRESENT'
invariants={str(p):sha(p) for p in [P(prop('FragmentPath'))]+[P(v) for v in prop('DropInPaths').split()]+[P(argv[argv.index(k)+1]) for k in ['--mcp-development-config-file','--mcp-dispatch-config-file']]};stage=P(tempfile.mkdtemp(prefix='.formal-port-',dir=str(base.parent) if real else str(O)));sp.check_call(['cp','-a',str(base)+'/.',str(stage)]);assert len([p for p in stage.rglob('*') if p.is_file() and p.name!='INSTALL_MANIFEST.json'])==len(files)
for p in paths:
 if (stage/p).exists():os.chmod(stage/p,0o644)
 (stage/p).write_bytes(payload[p]);os.chmod(stage/p,0o644);ast.parse(payload[p].decode())
for v in files:
 if v['path']==mod:v.update(sha256=sha(stage/mod),size=(stage/mod).stat().st_size)
 else:assert sha(stage/v['path'])==v['sha256']
mf['entries'].append({'path':add,'type':'file','mode':'0644','size':len(payload[add]),'sha256':sha(stage/add)});mf['file_count']=len(files)+1;assert len(set(v['path'] for v in mf['entries']))==len(mf['entries']);mf['formal_identity_port_overlay']={'result':result,'merge_commit':merge['merge_commit'],'parent':parent,'before_manifest_sha256':before,'mods':[mod],'adds':[add]};os.chmod(stage/'INSTALL_MANIFEST.json',0o644);(stage/'INSTALL_MANIFEST.json').write_text(json.dumps(mf,sort_keys=True,indent=2));os.chmod(stage/'INSTALL_MANIFEST.json',0o444)
code="import task_center_provenance_source as s,task_center_development_identity_entry as e,task_center_handoff_launch as l,inspect;assert callable(s.DevelopmentExecutorMapper);assert callable(e.main);assert 'db_path=args.db' in inspect.getsource(l.development_main);print('IMPORT_ONLY_MAPPER_ENTRY_LAUNCH_OK_NO_SOURCE_CONSTRUCTION')";sp.check_call(['/opt/tc-authority-venv/bin/python','-B','-c',code],env=dict(os.environ,PYTHONPATH=str(stage/'scripts'),PYTHONDONTWRITEBYTECODE='1'))
state={'at':time.time(),'dry':not real,'result':result,'merge_commit':merge['merge_commit'],'base':str(base),'before_manifest_sha256':before,'after_manifest_sha256':sha(stage/'INSTALL_MANIFEST.json'),'before_sha256':sha(base/mod),'after':{p:sha(stage/p) for p in paths},'file_count':mf['file_count'],'unlisted_changed':0,'pid':pid,'restarted':False,'activated':False,'invariants':invariants}
if not real:(O/'dry-state.json').write_text(json.dumps(state,indent=2));print(json.dumps(state));raise SystemExit(0)
assert json.load(open(O/'dry-state.json'))['after']==state['after'];assert P('/opt/xuanjun-task-center-test/current').resolve()==base and sha(base/'INSTALL_MANIFEST.json')==before;snap=O/('before-'+str(int(time.time())));snap.mkdir(mode=0o700)
for p in [mod,'INSTALL_MANIFEST.json']:shutil.copy2(base/p,snap/P(p).name)
(snap/'SHA256SUMS.json').write_text(json.dumps({p.name:sha(p) for p in snap.iterdir() if p.is_file()}));release=base.parent/(str(int(time.time()))+'-tc-formal-port-'+result[:7]);os.rename(stage,release);nxt=base.parent.parent/('.formal-next-'+str(os.getpid()));os.symlink(release,nxt);os.replace(nxt,'/opt/xuanjun-task-center-test/current')
try:
 assert prop('MainPID')==pid and prop('ActiveState')=='active';assert all(sha(p)==h for p,h in invariants.items())
 for v in mf['entries']:
  if v['type']=='file':assert sha(release/v['path'])==v['sha256']
 state.update(release=str(release),backup=str(snap),running_cwd=str(P('/proc/'+pid+'/cwd').resolve()),loaded_identity='UNCHANGED_DIRECT_APP_TEST_PROVIDER');(O/'install-state.json').write_text(json.dumps(state,indent=2));(E/'FORMAL-PORT-install-state.json').write_text(json.dumps(state,indent=2));print(json.dumps(state,sort_keys=True))
except BaseException:
 os.symlink(base,nxt);os.replace(nxt,'/opt/xuanjun-task-center-test/current');raise
