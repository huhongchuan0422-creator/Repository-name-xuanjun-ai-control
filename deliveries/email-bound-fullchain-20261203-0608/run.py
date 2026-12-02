import os,sys,json,subprocess,tarfile,io,secrets,base64,hashlib,datetime,contextlib,sqlite3
from pathlib import Path
from unittest.mock import patch
out=Path(__file__).resolve().parent;repo=Path('/home/xuanjun_dev/.openclaw/workspace-developer/deliveries/email-a847-rebase-20261129/git-a8477a5')
pin='3005ca82052165c250ce081a55f26b01cbbf73cc'
assert subprocess.check_output(['git','-C',str(repo),'rev-parse','HEAD']).decode().strip()==pin
source=out/'source';source.mkdir(mode=0o700,exist_ok=False)
raw=subprocess.check_output(['git','-C',str(repo),'archive',pin])
with tarfile.open(fileobj=io.BytesIO(raw)) as t:
 for m in t.getmembers():
  q=Path(m.name);assert not q.is_absolute() and '..' not in q.parts and not m.issym() and not m.islnk()
 t.extractall(source)
(source/'SOURCE_COMMIT').write_text(pin)
sys.path.insert(0,str(source))
from scripts import pr122_customer_ops as ops
from scripts.community_mail_delivery import local_sink_configuration
workspace=out/'isolated';workspace.mkdir(mode=0o700,exist_ok=False)
cfg=json.loads((source/'deploy/pr122-customer-center/local-mail-entry.example.json').read_text())
if 'config' in cfg:cfg=cfg['config']
cfg={k:v for k,v in cfg.items() if k in ['deployment_profile','keys','active_key','providers','local_mail']}
cfg['deployment_profile']='OFFICIAL_LOGIN_ONLY_V1'
cfg['local_mail']={'mode':'LOCAL_ONLY','root':str(workspace/'center'),'sink':str(workspace/'sink')}
cfg['keys']={'synthetic-isolated':base64.b64encode(secrets.token_bytes(32)).decode()};cfg['active_key']='synthetic-isolated'
config=workspace/'local.json';config.write_text(json.dumps(cfg));config.chmod(0o600)
readconfig=workspace/'readback.json';readconfig.write_text(json.dumps({'local_mail':cfg['local_mail']}));readconfig.chmod(0o600)
binding={'tested_source_commit':pin,'source_isolated_copy':str(source),'private_config_ref':str(config),'config_owner_uid':config.stat().st_uid,'config_mode':oct(config.stat().st_mode & 0o777),'binding_diff_fields':['local_mail.mode=LOCAL_ONLY','local_mail.root=<owned isolated center path>','local_mail.sink=<owned isolated sink path>','factory.mail_configuration=local_sink_configuration(local_mail.sink)'],'config_value_origins':{'deployment_profile':'existing LOCAL_ONLY template','providers':'existing synthetic shape only, no actual SMTP identity','keys/active_key':'program-generated ephemeral synthetic encryption material, private config only','local_mail.mode/root/sink':'original local_isolation strict schema, this authorized technical workspace','factory.mail_configuration':'original community_mail_delivery.local_sink_configuration, no new adapter'},'custody':'repair-installer email03 owns only this isolated technical config','live_B_configuration_changed':False,'runtime_f5_disk_d3_not_claimed_as_this_test':True,'implementation_sha256':{n:hashlib.sha256((source/n).read_bytes()).hexdigest() for n in ['scripts/pr122_customer_ops.py','scripts/community_mail_delivery.py','scripts/pr122_customer_core.py']}}
(out/'BINDING-DIFF.json').write_text(json.dumps(binding,indent=2))
trace={'started_at':datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(),'tested_source_commit':pin,'stage':'binding','steps':[],'network_attempts':0,'token_or_credentials_logged':False,'network_delivery':False,'formal_account_created':False}
network_calls=[]
def deny(*a,**k):network_calls.append(True);raise RuntimeError('TECHNICAL_NETWORK_FORBIDDEN')
def step(name,**facts):trace['stage']=name;trace['steps'].append({'stage':name,**facts});(out/'TRACE.json').write_text(json.dumps(trace,indent=2))
c=None
try:
 with contextlib.ExitStack() as stack:
  for target in ['socket.socket','socket.create_connection','smtplib.SMTP','smtplib.SMTP_SSL','urllib.request.urlopen']:stack.enter_context(patch(target,side_effect=deny))
  mail=local_sink_configuration(Path(cfg['local_mail']['sink']))
  c=ops.factory(cfg,mail_configuration=mail)
  step('binding',mail_ready=bool(c.mail_ready),local_only=True)
  address='fullchain-probe@local-mail.invalid';initial_password=secrets.token_urlsafe(24)
  result=c.register(address,initial_password)
  u=c.db.execute('SELECT id,verified FROM accounts').fetchone();uid=u['id'];receipt=c.mail_receipt(uid,'VERIFY')
  assert result['status']=='CHECK_VERIFICATION_CHANNEL' and receipt['state']=='ACCEPTED' and receipt.get('detail_code')=='LOCAL_SINK_PERSISTED'
  step('register_and_local_mailer',register_status=result['status'],account_count=c.db.execute('SELECT count(*) FROM accounts').fetchone()[0],verified_before=bool(u['verified']),outbox_count=c.db.execute('SELECT count(*) FROM outbox').fetchone()[0],provider_attempt_count=c.db.execute('SELECT count(*) FROM mail_provider_attempts').fetchone()[0],mail_state=receipt['state'],mail_detail=receipt['detail_code'])
  # New explicit authorization: synthetic verification value stays within this process.
  # Never emit/deposit it separately or read any customer/mailbox data.
  row=c.db.execute("SELECT id,payload FROM outbox WHERE user_id=? AND kind='VERIFY'",(uid,)).fetchone()
  payload=json.loads(c.decrypt(row['payload'],'outbox:'+row['id']));verification=payload['token']
  activation_password=secrets.token_urlsafe(24);verified=c.verify(verification,activation_password)
  assert verified['verified'] is True
  verification=None;payload=None
  step('verify',verified=True,challenge_used_count=c.db.execute("SELECT count(*) FROM challenges WHERE kind='verify' AND used=1").fetchone()[0],internal_synthetic_value_only=True)
  login=c.login(address,activation_password)
  resolved=c.session(login['token'],login['csrf']);assert resolved==uid
  step('login',session_authenticated=True,csrf_valid=True,same_registered_account=True)
  account=c.db.execute('SELECT verified,epoch FROM accounts WHERE id=?',(uid,)).fetchone()
  assert bool(account['verified']) and c.db.execute('SELECT count(*) FROM accounts').fetchone()[0]==1
  step('account_readback',account_count=1,verified=bool(account['verified']),activation_epoch_advanced=account['epoch']>=1,session_count=c.db.execute('SELECT count(*) FROM sessions').fetchone()[0])
  c.db.close();c=None
  back=ops.local_mail_command('local-mail-readback',str(readconfig));assert len(back['records'])==1
  controls=[r['control_state'] for r in back['records']]
  assert all(r['outcome']=='ACCEPTED' and r['detail']=='LOCAL_SINK_PERSISTED' for r in controls)
  step('independent_mail_metadata_readback',record_count=1,all_accepted=True,local_sink_persisted=True,network_delivery=False)
  login=None;initial_password=None;activation_password=None;address=None
 trace['network_attempts']=len(network_calls);assert not network_calls
 trace['result']='TECHNICAL_FULLCHAIN_PASS_NOT_LIVE_ACCEPTANCE';trace['stage']='complete'
except Exception as error:
 trace['result']='FAIL';trace['first_failure_stage']=trace['stage'];trace['error_class']=type(error).__name__
 # Error values and traceback are deliberately omitted to avoid credential disclosure.
finally:
 if c is not None:c.db.close()
 trace['network_attempts']=len(network_calls);trace['completed_at']=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat();(out/'TRACE.json').write_text(json.dumps(trace,indent=2))
print(json.dumps(trace,indent=2));sys.exit(0 if trace['result']=='TECHNICAL_FULLCHAIN_PASS_NOT_LIVE_ACCEPTANCE' else 1)
