import os,sys,json,hashlib,secrets,base64,subprocess,ast,datetime,contextlib
from pathlib import Path
from unittest.mock import patch
out=Path(__file__).resolve().parent;mode=sys.argv[1]
root=out/mode
if root.exists():assert mode=='candidate-3005' and not list(root.iterdir()),'EXISTING_EFFECT_RECONCILE_NO_REPLAY'
else:root.mkdir(mode=0o700)
results={'mode':mode,'started_at':datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(),'workspace':str(root),'network_delivery':False,'not_formal_account':True}
net_calls=[]
def deny(*a,**k):
 net_calls.append(True);raise RuntimeError('ISOLATED_NETWORK_FORBIDDEN')
with contextlib.ExitStack() as stack:
 for name in ['socket.socket','socket.create_connection','smtplib.SMTP','smtplib.SMTP_SSL','urllib.request.urlopen']:stack.enter_context(patch(name,side_effect=deny))
 if mode=='B-running-source':
  source=Path('/opt/xuanjun-task-center-test/releases/1796044702-tc-claim-targets-f5a4284');sys.path.insert(0,str(source))
  from scripts.pr122_customer_core import Center,Unavailable
  c=Center(root/'center',{'synthetic':secrets.token_bytes(32)},'synthetic')
  try:
   try:c.register('probe@isolated-mail.invalid',secrets.token_urlsafe(24));results['register']='UNEXPECTED_PASS'
   except Unavailable as e:results['register']='BLOCKED';results['first_runtime_failure']=str(e)
   results['account_count']=c.db.execute('SELECT count(*) FROM accounts').fetchone()[0];results['outbox_count']=c.db.execute('SELECT count(*) FROM outbox').fetchone()[0]
   results['default_mail_ready']=bool(c.mail_ready)
  finally:c.db.close()
  app=(source/'scripts/task_center_app.py').read_text();tree=ast.parse(app)
  literals=[n.s for n in ast.walk(tree) if isinstance(n,ast.Str)]
  results['user_registration_route_literal_present']=any(s.endswith('/api/register') or s=='/customer/center/api/register' for s in literals)
  results['oauth_register_is_dcr']=('DCR_REGISTER' in app and 'mcp_auth_store.register(value)' in app)
  results['source_sha256']=hashlib.sha256((source/'scripts/pr122_customer_core.py').read_bytes()).hexdigest()
 elif mode=='candidate-3005':
  source=Path('/home/xuanjun_dev/.openclaw/workspace-developer/deliveries/email-a847-rebase-20261129/git-a8477a5');sys.path.insert(0,str(source))
  from scripts import pr122_customer_ops as ops
  from scripts.community_mail_delivery import local_sink_configuration,read_local_sink
  from scripts.pr122_customer_core import Denied
  # Original LOCAL_ONLY template and factory. No transport monkeypatch, no fake Hosted provider.
  cfg=json.loads((source/'deploy/pr122-customer-center/local-mail-entry.example.json').read_text())
  # Template has explanatory wrapper; reuse its actual config shape if supplied.
  if 'config' in cfg:cfg=cfg['config']
  cfg={k:v for k,v in cfg.items() if k in ['deployment_profile','keys','active_key','providers','local_mail']}
  cfg['local_mail']={'mode':'LOCAL_ONLY','root':str(root/'center'),'sink':str(root/'sink')}
  cfg['keys']={'synthetic':base64.b64encode(secrets.token_bytes(32)).decode()};cfg['active_key']='synthetic'
  # Values are synthetic; resolve no SecretRef, authenticate no external provider.
  cfg['deployment_profile']='OFFICIAL_LOGIN_ONLY_V1'
  readback=root/'readback.json';readback.write_text(json.dumps({'local_mail':cfg['local_mail']}));readback.chmod(0o600)
  c=ops.factory(cfg,mail_configuration=local_sink_configuration(root/'sink'))
  password=secrets.token_urlsafe(24)
  try:
   r=c.register('probe@isolated-mail.invalid',password);results['register_response']=r['status']
   user=c.db.execute('SELECT id,verified FROM accounts').fetchone();receipt=c.mail_receipt(user['id'],'VERIFY')
   results['account_count']=c.db.execute('SELECT count(*) FROM accounts').fetchone()[0];results['account_verified']=bool(user['verified'])
   results['mail_state']=receipt['state'];results['mail_detail']=receipt.get('detail_code')
   results['outbox_count']=c.db.execute('SELECT count(*) FROM outbox').fetchone()[0];results['provider_attempt_count']=c.db.execute('SELECT count(*) FROM mail_provider_attempts').fetchone()[0]
   try:c.login('probe@isolated-mail.invalid',password);results['login_before_verification']='UNEXPECTED_PASS'
   except Denied as e:results['login_before_verification']=str(e)
   results['verification_link_consumption']='NOT_RUN_NO_TOKEN_READ'
  finally:c.db.close()
  snapshot=read_local_sink(root/'sink');results['synthetic_sink_record_count']=len(snapshot['records'])
  results['synthetic_sink_only']=all(r.get('network_delivery') is False for r in snapshot['records'])
  results['source_sha256']=hashlib.sha256((source/'scripts/pr122_customer_ops.py').read_bytes()).hexdigest()
  results['readback_config_ref']=str(readback)
 else:raise RuntimeError('UNKNOWN_MODE')
results['network_attempts']=len(net_calls);results['completed_at']=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat()
(out/(mode+'.json')).write_text(json.dumps(results,indent=2));print(json.dumps(results,indent=2))
