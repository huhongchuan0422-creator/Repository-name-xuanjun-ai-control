import sys,os,json,hashlib,importlib.util,socket,sqlite3,contextlib,base64,datetime
from pathlib import Path
from functools import partial
from email.message import Message
from types import SimpleNamespace
from unittest.mock import patch
E=Path(__file__).resolve().parent;root=Path('/opt/xuanjun-task-center-test/current').resolve();libs=E.parents[1]/'email-b-registration-20261203-0528/libs'
sys.path[:0]=[str(libs),str(root),str(root/'scripts')]
from scripts.pr122_customer_source import TrustedNginxSource,reject_untrusted,HEADER
from scripts import community_mail_delivery as mail
from scripts import community_mini_host_config as protected
from scripts import pr122_customer_http as http
spec=importlib.util.spec_from_file_location('original_unix_candidate',E/'task_center_pr122_mail_unix.py');candidate=importlib.util.module_from_spec(spec);spec.loader.exec_module(candidate)
assert hashlib.sha256((E/'task_center_pr122_mail_unix.py').read_bytes()).hexdigest()==json.loads((E/'INTAKE.json').read_text())['candidate_sha256']
# Real OS peer credentials; not an Nginx deployment/UID assertion.
a,b=socket.socketpair(socket.AF_UNIX,socket.SOCK_STREAM);tcp=socket.socket(socket.AF_INET,socket.SOCK_STREAM);headers=Message();headers[HEADER]='198.51.100.7';peer={}
def refused(label,fn):
 try:fn()
 except Exception as ex:peer[label]=str(ex)
 else:raise AssertionError('REFUSAL_NOT_OBSERVED:'+label)
try:
 assert TrustedNginxSource(os.geteuid())(a,headers)=='198.51.100.7';peer['matching_actual_socketpair_uid']='PASS'
 refused('wrong_uid',lambda:TrustedNginxSource(os.geteuid()+10000)(a,headers))
 duplicated=Message();duplicated[HEADER]='198.51.100.7';duplicated[HEADER]='198.51.100.8'
 refused('duplicate_header',lambda:TrustedNginxSource(os.geteuid())(a,duplicated))
 refused('tcp',lambda:TrustedNginxSource(os.geteuid())(tcp,headers))
 refused('uninjected_default',lambda:reject_untrusted(a,headers))
finally:a.close();b.close();tcp.close()
assert peer['wrong_uid']=='NGINX_PEER_REQUIRED' and peer['duplicate_header']=='SINGLE_PROXY_ORIGIN_REQUIRED' and peer['tcp']=='TRUSTED_UNIX_PROXY_REQUIRED' and peer['uninjected_default']=='TRUSTED_PROXY_NOT_CONFIGURED'
data=E/'synthetic-delta';data.mkdir(mode=0o700,exist_ok=False)
def write(n,x):
 p=data/n;p.write_text(json.dumps(x));p.chmod(0o600);return str(p.resolve())
secret=write('synthetic-secret.json',{'provider':'SMTP2GO','account_id':'synthetic','readback':{'secret':'SYNTHETIC_NOT_A_CREDENTIAL','limits':{'daily':10}}})
provider=write('synthetic-provider.json',{'version':1,'endpoint_allowlist':['https://api.smtp2go.com'],'bindings':[{'provider':'SMTP2GO','account_id':'synthetic','transport':'HTTP','endpoint':'https://api.smtp2go.com','quota_scope':'synthetic','from_address':'synthetic@example.invalid','secret_ref':'secretref://'+secret}]})
runtime=write('synthetic-runtime.json',{'deployment_profile':'OFFICIAL_LOGIN_ONLY_V1','mail_provider_config':provider})
counts={'real_network':0,'send':0,'fake_auth_shape':0,'serve_observation':0,'reader':0};observed={};reader=protected.load_protected;builder=mail.build_mail_configuration
# Reader stays original; wrapper counts only fixture paths, no secret values emitted.
def read(path):
 assert Path(path).is_relative_to(data);counts['reader']+=1;return reader(path)
def opener(req,timeout):
 assert req.full_url=='https://api.smtp2go.com/v3/stats/email_summary';counts['fake_auth_shape']+=1;return SimpleNamespace(status=200,read=lambda:b'{}',geturl=lambda:req.full_url)
def build(config,resolver,*a,**kw):return builder(config,resolver,opener=opener,address_resolver=lambda *a:[(2,1,6,'',('8.8.8.8',443))])
def observe(factory,providers,assets,**kw):
 counts['serve_observation']+=1;assert isinstance(factory,partial);assert factory.func is candidate.configured_center;assert len(factory.keywords['mail_configuration'][0])==1;assert providers is None;assert kw['deployment_profile']=='OFFICIAL_LOGIN_ONLY_V1';observed['original_factory_reference']=True;observed['mail_binding_passed_to_factory']=True;observed['original_profile_consumed']=True

def forbid(*a,**kw):counts['real_network']+=1;raise AssertionError('EXTERNAL_OR_DB_EFFECT_FORBIDDEN')
def send(*a,**kw):counts['send']+=1;raise AssertionError('SEND_FORBIDDEN')
with contextlib.ExitStack() as stack:
 for name in ['socket.socket.connect','socket.socket.connect_ex','socket.create_connection','socket.getaddrinfo','smtplib.SMTP','smtplib.SMTP_SSL','urllib.request.urlopen','sqlite3.connect']:stack.enter_context(patch(name,side_effect=forbid))
 stack.enter_context(patch.object(protected,'load_protected',side_effect=read));stack.enter_context(patch.object(candidate,'load_protected',side_effect=read));stack.enter_context(patch.object(mail,'build_mail_configuration',side_effect=build));stack.enter_context(patch.object(mail.ProviderHTTPTransport,'submit',side_effect=send));stack.enter_context(patch.object(candidate,'serve',side_effect=observe))
 candidate.serve_configured_customer(runtime,str(data))
assert counts=={'real_network':0,'send':0,'fake_auth_shape':1,'serve_observation':1,'reader':3}
mods={}
for n in ['scripts.pr122_customer_source','scripts.pr122_customer_http','scripts.community_mini_host_config','scripts.community_mail_delivery','scripts.pr122_customer_ops','scripts.pr122_customer_profile']:
 p=Path(sys.modules[n].__file__).resolve();assert p.is_relative_to(root);mods[n]={'relative_path':str(p.relative_to(root)),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}
r={'at':datetime.datetime.now().astimezone().isoformat(),'candidate_commit':'624f7c475d465162f866890c27e3ef594a0e1a07','candidate_sha256':hashlib.sha256((E/'task_center_pr122_mail_unix.py').read_bytes()).hexdigest(),'candidate_installed':False,'source_release_used_for_imports':str(root),'interpreter':'system Python3.11 with existing compatible comparison cache','private_service_runtime_tested':False,'real_type_modules_no_stubs':True,'real_unix_socketpair_peer_checks':peer,'socketpair_uid_is_test_process_not_claimed_nginx':True,'candidate_consumption':observed,'counts':counts,'serve_listener_substituted_only':True,'actual_listener_started':False,'business_db_opened':False,'actual_provider_material_read':False,'original_public_source_pins':mods,'deployment_route_approval':'NOT_ESTABLISHED_FROM_THIS_DELIVERY','fixed_customer_socket_contract':'/run/xuanjun-customer-api/http.sock','TC_TCP_launcher_changed':False}
(E/'DELTA-RESULT.json').write_text(json.dumps(r,indent=2));print(json.dumps(r,indent=2))
