from pathlib import Path
import os,pwd,json,subprocess,tarfile,hashlib,tempfile,shutil
E=Path(__file__).resolve().parent;record=json.loads((E/'install-eight.json').read_text());root=Path(record['release']);user=pwd.getpwnam('xuanjun-task-center-test');work=Path(tempfile.mkdtemp(prefix='email-b-account-delta-',dir='/home'));os.chown(work,user.pw_uid,user.pw_gid);os.chmod(work,0o700)
prepare=E.parents[1]/'delta-20261204-0015/pr122_login_config_prepare.py'
# Resolve pinned fixed775 source in the same original task, not any real config.
prepare=E.parents[1]/'delta-20261204-0015/pr122_login_config_prepare.py'
assert hashlib.sha256(prepare.read_bytes()).hexdigest()=='9df4a1547de79ed9e9b828dc13ebc8d459181276c28ed47c88c08dac0943e40a'
(work/'fixed_prepare.py').write_bytes(prepare.read_bytes());os.chown(work/'fixed_prepare.py',user.pw_uid,user.pw_gid)
with tarfile.open(str(E.parent/'B-A65-MINIMAL-CLOSURE-OVERLAY.tar.gz')) as t:s=t.extractfile('tests/test_b_launcher_closed_runtime.py').read().decode()
s=s[:s.index('class ClosedRuntimeDelta')]
s=s.replace("B/'launcher-consume-evidence-20261204/pr122_login_config_prepare.py'","P(__file__).parent/'fixed_prepare.py'")
s=s.replace("data=root/'synthetic';data.mkdir(mode=0o700)","data=P(__file__).parent/'synthetic';data.mkdir(mode=0o700)")
s=s.replace("actual_service_account_verified=False","actual_service_account_verified=(os.geteuid()=="+str(user.pw_uid)+")")
s=s.replace("baseline='LOCAL_D304_SOURCE_REPLICA_PLUS_KNOWN_CURRENT_RELEASE_PINS_NOT_FULL_REMOTE_SNAPSHOT'","baseline='ACTUAL_INSTALLED_D1A7_RELEASE_ORIGINAL_SERVICE_UID_COMPARISON_INTERPRETER'")
s+='\nprobe('+repr(str(root))+')\n';probe=work/'probe.py';probe.write_text(s);os.chown(probe,user.pw_uid,user.pw_gid)
# Preserve the initial real dependency failure; compare only already cached code, never a denied private venv.
comparison='--comparison-cache' in __import__('sys').argv
if comparison:
 shutil.copy2(E/'account-probe-state.json',E/('account-probe-prior-'+str(__import__('time').time_ns())+'.json'))
 # Do not reopen the evidence file denied to the outer caller.
 cache=E.parents[4]/'email-b-registration-20261203-0528/libs'
 cache=Path('/home/xuanjun_dev/.openclaw/workspace-repair-installer/deliveries/email-b-registration-20261203-0528/libs')
 shutil.copytree(cache,work/'comparison-deps')
 for item in [work/'comparison-deps']+list((work/'comparison-deps').rglob('*')):os.chown(item,user.pw_uid,user.pw_gid)
env={'PATH':'/usr/bin:/bin','HOME':str(work),'LANG':'C.UTF-8','PYTHONDONTWRITEBYTECODE':'1','PYTHONPATH':os.pathsep.join([str(root/'producer-test-assets/deps'),str(root),str(root/'scripts')])}
if comparison:env['PYTHONPATH']=str(work/'comparison-deps')+os.pathsep+env['PYTHONPATH']
def demote():os.setgroups([]);os.setgid(user.pw_gid);os.setuid(user.pw_uid)
r=subprocess.run(['/usr/bin/python3.11','-B',str(probe)],cwd=work,env=env,preexec_fn=demote,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=30)
state={'service_uid':user.pw_uid,'service_gid':user.pw_gid,'original_service_account_used':True,'release':str(root),'probe_dir':str(work),'interpreter':'/usr/bin/python3.11','not_original_private_service_venv':True,'exit':r.returncode,'live_service_restarted':False,'real_materials_used':False}
state['compatible_cached_comparison_dependencies_used']=comparison
state['original_live_service_runtime_verified']=False
if r.returncode==0:
 trace=json.loads(r.stdout);(E/'account-probe-trace.json').write_text(json.dumps(trace,indent=2));state.update(three_stage='PASS_SYNTHETIC_ACCOUNT_DELTA',module_count=len(trace['modules']),counters=trace['counters'],business_rows=trace['business_rows'])
else:
 err=r.stderr.decode(errors='replace');lines=err.strip().splitlines();state['first_error']=lines[-1] if lines else 'NO_ERROR_TEXT';state['three_stage']='FAILED_AT_FIRST_ERROR';(E/'account-probe-cache-error.txt').write_text(err)
(E/'account-probe-state.json').write_text(json.dumps(state,indent=2));print(json.dumps(state,indent=2))
