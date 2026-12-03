"""One maintenance startup composition probe, not the old four-test suite.
No live credentials, SecretRef files, listener, request, registration or send.
"""
import argparse,base64,contextlib,datetime,hashlib,json,secrets,socket,sqlite3,sys
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

ap=argparse.ArgumentParser()
ap.add_argument('--runtime',required=True)
ap.add_argument('--work-dir',required=True)
a=ap.parse_args();here=Path(__file__).resolve().parent;runtime=Path(a.runtime).resolve();work=Path(a.work_dir).resolve()
expected=json.loads((here/'MANIFEST.json').read_text())
assert expected['result']=='de3f90649cbb2db8e29dfbb76e0c3a8b5f653525'
module=runtime/'scripts/task_center_pr122_mail_boundary.py'
pin='c6e8ebeae06468be859c26430f1854551783ec1b87e34ee51d6222b53c90f312'
assert hashlib.sha256(module.read_bytes()).hexdigest()==pin,'RUNTIME_ENTRY_MISMATCH'
assert not work.exists(),'EXISTING_ATTEMPT_DO_NOT_REPLAY'
work.mkdir(mode=0o700,parents=False)
sys.path[:0]=[str(here),str(runtime),str(runtime/'scripts')]
from scripts import task_center_pr122_mail_boundary as boundary
from scripts.community_mail_delivery import build_mail_configuration
from trusted_startup_assembly import assemble_b_server
import cryptography,cffi,pycparser
counts={'real_network_attempts':0,'fake_http_auth_shapes':0,'fake_smtp_login_shapes':0,'fake_secret_resolver_calls':0,'fake_address_resolver_calls':0,'send_attempts':0,'no_listener_constructions':0}
trace={'started_at':datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(),'source_commit':expected['result'],'source_tree':expected['tree'],'runtime_entry_sha256':pin,'stage':'prepare','case_count':1,'old_tests_rerun':0,'runtime_versions':{'cryptography':cryptography.__version__,'cffi':cffi.__version__,'pycparser':pycparser.__version__}}
def forbid_network(*args,**kwargs):counts['real_network_attempts']+=1;raise AssertionError('REAL_NETWORK_FORBIDDEN')
def forbid_send(*args,**kwargs):counts['send_attempts']+=1;raise AssertionError('SEND_FORBIDDEN')
def resolver(reference,provider,account):
    assert reference=='secretref:///synthetic/assembly-only' and provider=='SMTP2GO' and account in ('assembly-http','assembly-smtp')
    counts['fake_secret_resolver_calls']+=1
    return {'secret':'SYNTHETIC_NOT_A_CREDENTIAL','username':'synthetic-only','password':'SYNTHETIC_NOT_A_CREDENTIAL','limits':{'daily':1}}
def opener(request,timeout):
    assert request.method=='POST' and request.full_url.endswith('/v3/stats/email_summary')
    counts['fake_http_auth_shapes']+=1
    return SimpleNamespace(status=200,read=lambda:b'{}',geturl=lambda:request.full_url)
def address_resolver(*args):
    counts['fake_address_resolver_calls']+=1
    return [(socket.AF_INET,socket.SOCK_STREAM,6,'',('8.8.8.8',443))]
class SyntheticSMTP:
    def __init__(self,*args,**kwargs):assert args==('smtp.smtp2go.com',587)
    def ehlo(self):pass
    def starttls(self,**kwargs):pass
    def login(self,username,password):
        assert username=='synthetic-only' and password=='SYNTHETIC_NOT_A_CREDENTIAL'
        counts['fake_smtp_login_shapes']+=1
    def quit(self):pass
    send_message=forbid_send
    sendmail=forbid_send
class NoListenerServer:
    """Replace only the socket-owning infrastructure constructor, not make_server."""
    def __init__(self,address,handler):
        counts['no_listener_constructions']+=1
        self.server_address=address;self.RequestHandlerClass=handler;self.closed=False
    def server_close(self):self.closed=True
captured={};center=None;server=None
real_app=boundary.App
real_make_server=boundary.task_center_app.make_server
def observe_original_app(*args,**kwargs):
    captured['factory']=args[0];captured['source']=kwargs['source_identity'];captured['providers']=args[1]
    return real_app(*args,**kwargs)
try:
    with contextlib.ExitStack() as stack:
        for name in ('socket.socket','socket.create_connection','socket.getaddrinfo','smtplib.SMTP','smtplib.SMTP_SSL','urllib.request.urlopen'):
            stack.enter_context(patch(name,side_effect=forbid_network))
        stack.enter_context(patch.object(boundary.task_center_app,'TaskCenterHTTPServer',NoListenerServer))
        tc_make=stack.enter_context(patch.object(boundary.task_center_app,'make_server',wraps=real_make_server))
        stack.enter_context(patch.object(boundary,'App',side_effect=observe_original_app))
        stack.enter_context(patch.object(boundary,'local_center',side_effect=AssertionError('LOCAL_FALLBACK_FORBIDDEN')))
        trace['stage']='construct_fake_original_mail_configuration'
        endpoints=['https://api.smtp2go.com','smtp.smtp2go.com:587']
        protected_mail_fixture={'version':1,'endpoint_allowlist':endpoints,'bindings':[
            {'provider':'SMTP2GO','account_id':'assembly-http','transport':'HTTP','endpoint':endpoints[0],'quota_scope':'assembly-http-only','from_address':'fixture@example.invalid','secret_ref':'secretref:///synthetic/assembly-only'},
            {'provider':'SMTP2GO','account_id':'assembly-smtp','transport':'SMTP','endpoint':endpoints[1],'quota_scope':'assembly-smtp-only','from_address':'fixture@example.invalid','secret_ref':'secretref:///synthetic/assembly-only'}]}
        bindings,transports=build_mail_configuration(protected_mail_fixture,resolver,opener=opener,smtp_factory=SyntheticSMTP,address_resolver=address_resolver)
        assert len(bindings)==2 and len(transports)==2
        # Block business sends even in the synthetic transports after auth-shape construction.
        for transport in transports.values():
            for method in ('send','submit'):
                if hasattr(transport,method):stack.enter_context(patch.object(transport,method,side_effect=forbid_send))
        config={'deployment_profile':'OFFICIAL_LOGIN_ONLY_V1','keys':{'synthetic':base64.b64encode(secrets.token_bytes(32)).decode()},'active_key':'synthetic','providers':{'smtp':{'host':'synthetic.invalid'}},'local_mail':{'mode':'LOCAL_ONLY','root':str(work/'center'),'sink':str(work/'unused-local-sink')}}
        tc_db=work/'tc-empty.sqlite';sqlite3.connect(str(tc_db)).close()
        trace['stage']='trusted_startup_assembly_to_real_B_and_TC_constructors'
        source_adapter=boundary.reject_untrusted
        server=assemble_b_server(str(tc_db),secrets.token_bytes(32),'synthetic-tenant','synthetic-principal',protected_config=config,assets=work,source_identity=source_adapter,bindings=bindings,transports=transports,port=0,outbound_enabled=False)
        assert tc_make.call_count==1 and server.RequestHandlerClass.__name__=='BHandler'
        assert server.codex_worker is None and server.mcp_worker is None
        assert captured['source'] is source_adapter and captured['providers'] is None
        trace['stage']='actual_App_factory_consumes_explicit_configuration'
        center=captured['factory']()
        assert center.mail_ready and center.mail_delivery.transports is transports
        assert {b.transport for b in center.mail_delivery.bindings}=={'HTTP','SMTP'}
        zero={name:center.db.execute('SELECT count(*) FROM '+name).fetchone()[0] for name in ('accounts','sessions','outbox','mail_provider_attempts')}
        assert all(n==0 for n in zero.values()) and not (work/'unused-local-sink').exists()
        trace.update({'original_make_b_server_executed':True,'original_make_server_executed':tc_make.call_count==1,'original_App_and_factory_executed':True,'explicit_transport_object_identity_preserved':True,'configuration_consumed':True,'consumed_transport_kinds':['HTTP','SMTP'],'source_identity_forwarded_unchanged':True,'source_identity_test_uses_original_reject_untrusted':True,'source_identity_authorization_granted':False,'TC_PR122_identity_mapping_created':False,'business_row_counts':zero,'local_sink_fallback':False,'listener_substituted_only':True,'listener_started':False,'real_provider_authentication':False,'real_secretref_file_reads':0})
        center.db.close();center=None;server.server_close()
    assert counts['real_network_attempts']==0 and counts['send_attempts']==0
    assert counts['fake_http_auth_shapes']==1 and counts['fake_smtp_login_shapes']==1
    assert hashlib.sha256(module.read_bytes()).hexdigest()==pin
    trace['stage']='complete';trace['result']='STARTUP_ASSEMBLY_TECHNICAL_PASS_NOT_DEPLOYED'
except Exception as error:
    trace.update({'result':'FAIL','first_failure_stage':trace['stage'],'error_class':type(error).__name__})
finally:
    if center is not None:center.db.close()
    if server is not None and not server.closed:server.server_close()
    trace['counters']=counts;trace['completed_at']=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat()
    (here/'STARTUP-ASSEMBLY-TRACE.json').write_text(json.dumps(trace,indent=2))
print(json.dumps(trace,indent=2))
sys.exit(0 if trace['result']=='STARTUP_ASSEMBLY_TECHNICAL_PASS_NOT_DEPLOYED' else 1)
