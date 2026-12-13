"""Fixed domestic first-install controller, separate review and exact plan permit.
No account/user creation, dependency installation, credential generation or DNS.
The Owner supplies pre-reviewed runtime, non-root account and private config.
Plan is read-only. Unknown/partial states never allow blind apply retry.
"""
import argparse
import json
import os
import pwd
import socket
import stat
import subprocess
import sys
import time
import urllib.request
from pathlib import Path
from scripts.pr122_customer_core import Denied,canonical,digest,private_path,secure_write
from scripts.pr122_customer_attempts import Attempts, SAFE_ERRORS, validate_approval
from scripts.pr122_customer_review import trust_digest
from scripts import pr122_customer_profile as deployment

CODE=Path('/usr/local/lib/xuanjun-customer-center')
CONFIG=Path('/etc/xuanjun-customer-center')
STATE=Path('/var/lib/xuanjun-customer-release')
DATA=Path('/var/lib/xuanjun-customer-center')
HTTPS=Path('/etc/nginx/conf.d/pr122-apex-https.conf')
SNIPPET=Path('/etc/nginx/pr122-customer-center/locations.conf')
CURRENT=Path('/var/www/wenwenwenyiyiyi.work/current')
UNIT=Path('/etc/systemd/system')
TXN='pr122-customer-center-install-20261016'
ANCHOR=b'include /etc/nginx/pr122-site-hub/locations.conf;'
INCLUDE=b'include /etc/nginx/pr122-customer-center/locations.conf;\n    '
UNITS=('xuanjun-customer-center.service','xuanjun-customer-delivery.service','xuanjun-customer-delivery.timer','xuanjun-customer-publication.service','xuanjun-customer-publication.socket','xuanjun-customer-publication.timer')
LOCK=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock')
OWNER='huhongchuan0422-creator'
REPO=OWNER+'/Repository-name-xuanjun-ai-control'

def need(ok,msg):
    if not ok:raise Denied('HOLD:'+msg)
class CommandFailure(Denied):
    def __init__(self,args,returncode=None,stderr=b'',result_unknown=False):
        super().__init__('HOLD:COMMAND:'+args[0])
        self.returncode=returncode;self.stderr_sha256=digest(stderr);self.result_unknown=result_unknown

def run(args):
    try:p=subprocess.run(args,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=45)
    except subprocess.TimeoutExpired:raise CommandFailure(args,result_unknown=True) from None
    if p.returncode!=0:raise CommandFailure(args,p.returncode,p.stderr)
    return p.stdout

def source(source):
    source=private_path(source);raw=(source/'CUSTOMER_MANIFEST.json').read_bytes();manifest=json.loads(raw);files={}
    for row in manifest['files']:
        relative=Path(row['path']);need(not relative.is_absolute() and '..' not in relative.parts,'SOURCE_PATH')
        p=private_path(source/relative);b=p.read_bytes();need(len(b)==row['size'] and digest(b)==row['sha256'],'SOURCE_HASH');files[row['path']]=b
    need(len(files)==len(manifest['files']),'SOURCE_DUPLICATE');return manifest,raw,files

def inventory():
    # Reuse actual production Nginx source discovery, not guessed selectors/files.
    from scripts.pr122_site_hub_host_preflight import nginx_source
    value=nginx_source();need(value['status']=='SOURCE_INVENTORY_COMPLETE' and value['disk_config_trust'],'NGINX_TRUST')
    from scripts.pr122_site_hub_combined import Ops
    return {'files':{p:x['sha256'] for p,x in value['files'].items()},'master':Ops().nginx_identity()}

def private_config(path):
    private_path(path)
    parent=Path(path).parent
    need(parent.stat().st_uid==0 and not parent.stat().st_mode&0o022,'ROOT_CONFIG_DIRECTORY_REQUIRED')
    s=path.stat();need(s.st_uid==0 and stat.S_ISREG(s.st_mode) and not s.st_mode&0o077,'ROOT_CONFIG_MODE');return json.loads(path.read_bytes())

def isolated_python_identity():
    executable=Path('/usr/local/lib/xuanjun-customer-runtime/venv/bin/python')
    config=executable.parent.parent/'pyvenv.cfg'
    for target in (executable,config):
        private_path(target)
        for item in (target,*target.parents):
            info=item.lstat();need(info.st_uid==0 and not info.st_mode&0o022,'ISOLATED_RUNTIME_ROOT_OWNERSHIP')
        need(target.is_file() and target.stat().st_nlink==1,'ISOLATED_RUNTIME_REGULAR_FILE')
    base=Path('/usr/bin/python3').resolve(strict=True)
    need(digest(executable.read_bytes())==digest(base.read_bytes()),'PINNED_SYSTEM_PYTHON_COPY_REQUIRED')
    values=dict(line.split(' = ',1) for line in config.read_text().splitlines() if ' = ' in line)
    need(values.get('include-system-site-packages')=='false' and values.get('version','').startswith('3.11.'),'ISOLATED_RUNTIME_CONFIGURATION')
    return {'path':str(executable),'sha256':digest(executable.read_bytes()),'config_sha256':digest(config.read_bytes())}

def first_identity_evidence(descriptor,manifest_sha256,now):
    """Consume existing protected evidence; never collect or certify target facts."""
    from scripts import pr122_customer_workflow_request as request
    def first_json(raw):
        # Parse the decoded text: passing bytes lets json.loads autodetect
        # UTF-16/32, including ASCII encodings that also decode as UTF-8+NUL.
        need(type(raw) is bytes and len(raw)<=request.MAX_JSON,'REQUEST_JSON_SIZE')
        def pairs(items):
            result={}
            for key,value in items:
                need(key not in result,'REQUEST_DUPLICATE_KEY');result[key]=value
            return result
        try:
            return json.loads(raw.decode('utf-8',errors='strict'),object_pairs_hook=pairs,
                              parse_constant=lambda _:(_ for _ in ()).throw(ValueError()))
        except (ValueError,UnicodeError,RecursionError):
            raise Denied('HOLD:INITIAL_EVIDENCE_UTF8_JSON') from None
    need(type(descriptor) is dict and set(descriptor)=={'path','sha256'},'INITIAL_EVIDENCE_DESCRIPTOR')
    path=deployment.first_evidence_path(descriptor['path'])
    raw=request.read_bytes(path,protected=True)
    need(digest(raw)==descriptor['sha256'],'INITIAL_EVIDENCE_HASH')
    record=first_json(raw)
    deployment._first_identity_header(record,manifest_sha256,now)
    observation_raw=request.read_bytes(record['observation_ref'],protected=True)
    need(digest(observation_raw)==record['observation_sha256'],'INITIAL_OBSERVATION_HASH')
    deployment.validate_first_identity_record(record,first_json(observation_raw),
                                             manifest_sha256=manifest_sha256,now=now)
    return True

def manual_operator(config):
    """Bind the actual interactive sudo caller. Never infer a role from a missing key."""
    need(deployment.initialization_mode(config)==deployment.INITIAL_LOGIN,'MANUAL_FIRST_LOGIN_ONLY')
    uid=os.environ.get('SUDO_UID','')
    need(os.geteuid()==0 and os.isatty(0) and uid.isdecimal() and 0<int(uid)<2**32-1,
         'MANUAL_OPERATOR_REQUIRED')
    user=pwd.getpwuid(int(uid)).pw_name
    need(user==os.environ.get('SUDO_USER') and user!=OWNER,'MANUAL_OPERATOR_MISMATCH')
    return {'mode':'MANUAL_FIRST_LOGIN_V1','uid':int(uid),'user':user}

def plan(folder,first_install=False,*,manual_install=False):
    """Static whole-scope plan. first_install=True defers only the two
    DYNAMIC_FIELDS identity probes (protected venv bytes, service account)
    that the ACCOUNT/RUNTIME stages create; both are re-run live and enforced
    verbatim by workflow_apply (release.plan(folder) after the approved
    stage checkpoints, DYNAMIC-stripped equality against the signed static
    plan). Every other check executes identically and never on synthetic
    substitutes: no dynamic value is invented or reported here."""
    need(os.geteuid()==0 and os.uname().nodename=='iZvt5t8tlrm8oiZ','HOST_OR_ROOT')
    manifest,raw,files=source(folder)
    need(sys.version_info[:2]>=(3,11),'PYTHON_3_11_REQUIRED')
    runtime_identity=None if first_install else isolated_python_identity()
    import cryptography
    need(cryptography.__version__=='46.0.3','REVIEWED_CRYPTOGRAPHY_46_0_3_REQUIRED')
    account=None if first_install else pwd.getpwnam('xuanjun-customer')
    if account is not None:need(account.pw_uid>0 and account.pw_gid>0 and account.pw_shell in ('/sbin/nologin','/usr/sbin/nologin','/bin/false'),'ISOLATED_ACCOUNT_REQUIRED')
    for p in (CODE,DATA,SNIPPET.parent,STATE/TXN,*[UNIT/u for u in UNITS]):need(not os.path.lexists(p),'PREEXISTING:'+str(p))
    from scripts.pr122_customer_core import Center
    from scripts.pr122_customer_providers import Providers
    c=private_config(CONFIG/'config.json');runtime=private_config(CONFIG/'runtime.json')
    from scripts.pr122_customer_ops import validate_runtime_contexts
    validate_runtime_contexts(c,runtime)
    need(c['keys']==runtime['keys'] and c['active_key']==runtime['active_key'] and c['providers']==runtime['providers'],'CONFIG_BINDING')
    deployment.validate_admin_keys(c)
    selected=deployment.validate_pair(c,runtime)
    login_only=selected==deployment.LOGIN_ONLY
    if not login_only:
        publisher=private_config(CONFIG/'publisher.json')
        need(set(publisher)=={'keys','active_key','authority_sign_key','preview_test_trust'} and publisher['keys']==c['keys'] and publisher['active_key']==c['active_key'] and publisher['authority_sign_key']==c['authority_verify_key'],'PUBLISHER_CONFIG_BINDING')
        test_trust=publisher['preview_test_trust']
        need(type(test_trust) is dict and set(test_trust)=={'source_writer_principal','keys','allowed_harness_sha256'} and bool(test_trust['keys']) and bool(test_trust['allowed_harness_sha256']),'ENROLLED_TEST_PUBLISHER_REQUIRED')
        from scripts.pr122_customer_delivery_source import validate_test_trust
        validate_test_trust(test_trust)
        providers=Providers(runtime['providers']).status();need(all(runtime['providers'].get(k) for k in ('smtp','telegram','feishu','secretref','web_ai')),'REAL_PROVIDER_CONFIG_REQUIRED')
    # Source-only tests cannot satisfy actual scan/KMS/provider/authority evidence.
    acceptance=private_config(CONFIG/'TARGET_ACCEPTANCE.json')
    required=('canonical_identity_mapping','canonical_order_contract_export','canonical_customer_project_mapping','key_backup_recovery','scanner_clean_and_eicar','smtp_verified_account_recovery','telegram_callback_identity','feishu_callback_identity','secretref_metadata_authority','web_ai_provider_identity','telegram_token_path_confidentiality','preview_test_signer_custody')
    if login_only:required=deployment.LOGIN_ACCEPTANCE
    need(set(acceptance)=={'manifest_sha256','evidence'} and acceptance['manifest_sha256']==digest(raw) and set(acceptance['evidence'])==set(required),'TARGET_ACCEPTANCE_BINDING')
    for key in required:
        v=acceptance['evidence'][key];need(type(v) is dict and set(v)=={'sha256','path'} and len(v['sha256'])==64,'TARGET_EVIDENCE_SCHEMA')
        p=private_path(v['path']);need(p.is_absolute() and str(p).startswith('/var/lib/xuanjun-customer-preflight/') and p.stat().st_uid==0 and not p.stat().st_mode&0o077 and digest(p.read_bytes())==v['sha256'],'TARGET_EVIDENCE_HASH')
    if deployment.initialization_mode(c)==deployment.INITIAL_LOGIN:
        first_identity_evidence(acceptance['evidence']['canonical_identity_mapping'],digest(raw),time.time())
    import grp
    grp.getgrnam('nginx')
    need(not os.path.lexists('/run/xuanjun-customer-api/http.sock'),'SOCKET_OCCUPIED')
    nginx=run(['/usr/sbin/nginx','-T'])
    import re
    need(not re.search(rb'^\s*(?:real_ip_header|set_real_ip_from|real_ip_recursive)\s',nginx,re.M),'REALIP_CHAIN_REQUIRES_SEPARATE_VERIFIED_MAPPING')
    need(re.search(rb'^\s*user\s+nginx(?:\s+nginx)?\s*;',nginx,re.M),'PINNED_NGINX_WORKER_USER_REQUIRED')
    need(b'/customer/center' not in nginx,'EXISTING_CUSTOMER_LOCATION')
    old=private_path(HTTPS).read_bytes();need(old.count(ANCHOR)==1 and INCLUDE not in old,'HTTPS_ANCHOR')
    baseline=inventory();run(['/usr/sbin/nginx','-t'])
    nginx_uid=pwd.getpwnam('nginx').pw_uid
    need(nginx_uid>0,'NON_ROOT_NGINX_WORKER_REQUIRED')
    need(type(manual_install) is bool,'INVALID_INSTALL_MODE')
    if manual_install:
        need(login_only,'MANUAL_FIRST_LOGIN_ONLY')
        authority={'manual_operator':manual_operator(c)}
    else:
        authority={'review_trust_sha256':trust_digest(private_config(CONFIG/'INDEPENDENT_REVIEW_TRUST.json'))}
    tar_sha=archive_binding(folder,manifest,raw)
    result={'source_tree':manifest['source_tree'],'artifact_tar_sha256':tar_sha,'scope_sha256':digest(canonical(manifest['files'])),**authority,'state':'READONLY_PLAN','transaction':TXN,'manifest_sha256':digest(raw),'source_commit':manifest['source_commit'],'main_current':os.readlink(CURRENT),'previous_https_sha256':digest(old),'nginx':baseline,'config_sha256':digest((CONFIG/'config.json').read_bytes()),'runtime_config_sha256':digest((CONFIG/'runtime.json').read_bytes()),'target_acceptance_sha256':digest((CONFIG/'TARGET_ACCEPTANCE.json').read_bytes()),'production_changes':0}
    if not first_install:result={'isolated_python':runtime_identity,'account_uid':account.pw_uid,'account_gid':account.pw_gid,**result}
    if login_only:
        result.update(deployment_profile=deployment.LOGIN_ONLY,permit_window_seconds=deployment.WINDOW_SECONDS,
                      login_acceptance_sha256=digest(canonical(acceptance['evidence'])))
    else:
        result.update(publisher_config_sha256=digest((CONFIG/'publisher.json').read_bytes()),
                      telegram_credential_evidence_sha256=acceptance['evidence']['telegram_token_path_confidentiality']['sha256'])
    if 'permit_window_seconds' in c:
        need(type(c['permit_window_seconds']) is int and c['permit_window_seconds']==deployment.WINDOW_SECONDS,'CONFIG_FIVE_HOUR_WINDOW')
        result['permit_window_seconds']=c['permit_window_seconds']
    return result

def archive_binding(folder,manifest,manifest_raw):
    import tarfile
    archive=private_path(Path(folder).parent/'PR122_CUSTOMER_CENTER_REVIEW_ONLY.tar.gz')
    raw=archive.read_bytes();need(len(raw)<=10_000_000,'SOURCE_ARCHIVE_SIZE')
    expected={'customer-center/'+x['path']:x for x in manifest['files']};seen=set()
    with tarfile.open(archive,mode='r:gz') as t:
        for m in t:
            need(m.isfile() and m.name not in seen and not m.name.startswith('/') and '..' not in Path(m.name).parts and m.size<=8_000_000,'SOURCE_ARCHIVE_MEMBER');seen.add(m.name)
            if m.name=='customer-center/CUSTOMER_MANIFEST.json':need(t.extractfile(m).read()==manifest_raw,'ARCHIVE_MANIFEST')
            else:
                need(m.name in expected,'ARCHIVE_EXTRA');x=expected[m.name];need(m.size==x['size'] and digest(t.extractfile(m).read())==x['sha256'],'ARCHIVE_FILE_HASH')
    need(seen==set(expected)|{'customer-center/CUSTOMER_MANIFEST.json'},'ARCHIVE_INCOMPLETE')
    return digest(raw)

def github(path):
    headers={'Accept':'application/vnd.github+json','User-Agent':'PR122-Customer-Controlled-Release'}
    credential=CONFIG/'github-readonly-token'
    try:
        credential.lstat()
    except FileNotFoundError:
        import re
        need(re.fullmatch(r'(?:issues/comments/[0-9]+|actions/(?:artifacts|runs)/[0-9]+|git/commits/[a-f0-9]{40})',path),
             'UNEXPECTED_PUBLIC_METADATA_PATH')
    else:
        token=private_path(credential);st=token.stat()
        need(st.st_uid==0 and not st.st_mode&0o077,'GITHUB_READONLY_CREDENTIAL')
        headers['Authorization']='Bearer '+token.read_text().strip()
    req=urllib.request.Request('https://api.github.com/repos/'+REPO+'/'+path,headers=headers)
    from scripts.pr122_customer_providers import NoRedirect
    with urllib.request.build_opener(NoRedirect()).open(req,timeout=15) as r:
        raw=r.read(2_000_001);need(len(raw)<=2_000_000,'GITHUB_RESPONSE_LIMIT');return json.loads(raw)

def gate(comment_id,expected_plan,fetch=github):
    c=fetch('issues/comments/'+str(comment_id));need(c['id']==comment_id and c['user']['login']==OWNER and c['issue_url'].endswith('/issues/122') and c['body'].startswith('XUANJUN_CUSTOMER_INSTALL\n'),'APPROVAL_ORIGIN')
    a=json.loads(c['body'].split('\n',1)[1]);need(a['decision']=='INSTALL_APPROVED' and a['transaction']==TXN and a['plan_sha256']==digest(canonical(expected_plan)) and a['manifest_sha256']==expected_plan['manifest_sha256'] and a['source_commit']==expected_plan['source_commit'] and validate_approval(a)>=1 and a['rollback_approved'] is True,'APPROVAL_BINDING')
    deployment.validate_window(a,expected_plan,time.time())
    if 'manual_operator' in expected_plan:
        from scripts.pr122_customer_workflow import validate_contract
        need(deployment.is_login(expected_plan) and 'review_trust_sha256' not in expected_plan
             and 'review_comment_id' not in a and a.get('manual_operator')==expected_plan['manual_operator']
             and a['manual_operator']==manual_operator(private_config(CONFIG/'config.json')),
             'MANUAL_APPROVAL_SCOPE')
        need(c['issue_url']=='https://api.github.com/repos/'+REPO+'/issues/122'
             and a.get('source_writer_principal')==OWNER and a.get('separate_installer') is True
             and a['manual_operator']['user']!=a['source_writer_principal'],'MANUAL_SEPARATION')
        validate_contract(expected_plan,a)
        for field in ('source_tree','scope_sha256','artifact_tar_sha256','login_acceptance_sha256'):
            need(a[field]==expected_plan[field],'MANUAL_OBJECT_DRIFT:'+field)
        commit=fetch('git/commits/'+a['source_commit'])
        need(commit['sha']==a['source_commit'] and commit['tree']['sha']==a['source_tree'],'IMMUTABLE_GIT_TREE')
        need(type(a.get('artifact_id')) is int and a['artifact_id']>0
             and type(a.get('ci_run_id')) is int and a['ci_run_id']>0,'MANUAL_ARTIFACT_ID')
        artifact=fetch('actions/artifacts/'+str(a['artifact_id']))
        need(artifact['id']==a['artifact_id'] and artifact['expired'] is False
             and artifact['workflow_run']['id']==a['ci_run_id']
             and artifact['workflow_run']['head_sha']==a['source_commit']
             and artifact['digest']=='sha256:'+a['artifact_zip_sha256'],'MANUAL_ARTIFACT_BINDING')
    else:
        verify_signed_review(c,a,comment_id,expected_plan,fetch)
    ci=fetch('actions/runs/'+str(a['ci_run_id']));need(ci['conclusion']=='success' and ci['head_sha']==a['source_commit'] and ci['path']=='.github/workflows/pr122-customer-center.yml' and ci['event'] in ('push','workflow_dispatch'),'EXACT_CUSTOMER_CI')
    return a

def verify_signed_review(c,a,comment_id,expected_plan,fetch):
    r=fetch('issues/comments/'+str(a['review_comment_id']))
    need(r['id']!=comment_id and r['user']['login']==OWNER and r['issue_url'].endswith('/issues/122'),'REVIEW_RECORD_ORIGIN')
    trust_raw=private_path(CONFIG/'INDEPENDENT_REVIEW_TRUST.json').read_bytes()
    from scripts.pr122_customer_review import trust_digest
    need(trust_digest(json.loads(trust_raw))==expected_plan['review_trust_sha256'],'OWNER_REVIEW_TRUST_DRIFT')
    trust=private_config(CONFIG/'INDEPENDENT_REVIEW_TRUST.json')
    from scripts.pr122_customer_review import verify
    verify(r,c,a,expected_plan,trust,fetch)

def atomic_json(p,d):
    import secrets
    temp=p.with_name(p.name+'.new-'+secrets.token_hex(8));secure_write(temp,canonical(d));os.replace(temp,p)
    fd=os.open(p.parent,os.O_RDONLY|os.O_DIRECTORY)
    try:os.fsync(fd)
    finally:os.close(fd)

def runtime_check(expected_uid):
    pid=run(['/usr/bin/systemctl','show',UNITS[0],'-p','MainPID','--value']).decode().strip();need(pid.isdigit() and int(pid)>1,'RUNTIME_PID')
    proc=Path('/proc')/pid;status=(proc/'status').read_text();uid=status.split('Uid:')[1].split()[0]
    need(int(uid)==expected_uid and uid!='0','NON_ROOT_RUNTIME')
    need('NoNewPrivs:\t1' in status and int(status.split('CapEff:')[1].split()[0],16)==0,'RUNTIME_PRIVILEGES')
    need(os.readlink(proc/'ns/mnt')!=os.readlink('/proc/1/ns/mnt'),'SEPARATE_MOUNT_NAMESPACE')

def workflow_apply(folder,comment,expected_plan,operations=None):
    """Original release authority/lock entry for an explicitly approved full scope.

    Internal callable only. No new root command or runtime permission is exposed.
    Target-specific adapters must be reviewed and supplied by the original
    protected caller; absent adapters never fall back to the partial installer.
    """
    from scripts.pr122_customer_workflow import Coordinator, validate_contract
    need(os.geteuid()==0 and os.uname().nodename=='iZvt5t8tlrm8oiZ','HOST_OR_ROOT')
    import fcntl
    fd=os.open(private_path(LOCK),os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW,0o600)
    with os.fdopen(fd,'w') as held:
        fcntl.flock(held,fcntl.LOCK_EX|fcntl.LOCK_NB)
        approval=gate(comment,expected_plan)
        validate_contract(expected_plan,approval)
        if operations is None:
            from scripts.pr122_customer_workflow_operations import OriginalOperations
            from scripts import pr122_customer_workflow_request as request
            inputs=request.read_json(CONFIG/'WHOLE_WORKFLOW_INPUTS.json',protected=True)
            manifest,raw,_=source(folder)
            request.validate_inputs(expected_plan,inputs,manifest,raw)
            need(inputs['stages']['CHANNEL_REBIND']['zip_sha256']==approval.get('artifact_zip_sha256'),
                 'WORKFLOW_ENTRY_ARTIFACT_BINDING')
            need(archive_binding(folder,manifest,raw)==expected_plan['artifact_tar_sha256'],
                 'WORKFLOW_ENTRY_ARCHIVE_BINDING')
            operations=OriginalOperations(sys.modules[__name__],folder,expected_plan,inputs)
        return Coordinator(sys.modules[__name__],folder,comment,expected_plan,
                           approval,operations,held.fileno()).run()


def workflow_entry(folder,comment):
    """Fixed original CLI adapter. Root-private data cannot supply executable adapters."""
    from scripts import pr122_customer_workflow_request as request
    need(type(comment) is int and comment>0 and type(folder) is str and bool(folder),'WORKFLOW_ENTRY_ARGUMENTS')
    need(os.getuid()==os.geteuid()==os.getgid()==os.getegid()==0 and os.uname().nodename=='iZvt5t8tlrm8oiZ'
         and os.environ.get('SUDO_UID') != '1002','WORKFLOW_DIRECT_OWNER_REQUIRED')
    from scripts.pr122_customer_attempts import protected_directory
    protected_directory(Path(folder))
    plan_value=request.read_json(CONFIG/'WHOLE_WORKFLOW_PLAN.json',protected=True)
    inputs=request.read_json(CONFIG/'WHOLE_WORKFLOW_INPUTS.json',protected=True)
    manifest,raw,files=source(folder)
    request.validate_inputs(plan_value,inputs,manifest,raw)
    need(archive_binding(folder,manifest,raw)==plan_value['artifact_tar_sha256'],
         'WORKFLOW_ENTRY_ARCHIVE_BINDING')
    # Bind this new entry and its fixed coordinator/adapter dependencies to the
    # exact reviewed source, in addition to each existing stage implementation.
    from scripts import pr122_customer_workflow as coordinator
    from scripts import pr122_customer_workflow_operations as operations
    from scripts import pr122_customer_preparation as preparation
    from scripts import pr122_customer_runtime_stage as runtime_stage
    from scripts import pr122_customer_workflow_apply as customer
    from scripts import pr122_customer_resume as resume
    from scripts import pr122_customer_attempts as attempts
    from scripts import pr122_customer_review as review
    for module in (sys.modules[__name__],request,coordinator,operations,preparation,runtime_stage,customer,resume,attempts,review,
                   operations.runtime,operations.channel,operations.account,operations.bootstrap,operations.probe,deployment):
        name=module.__name__.replace('.','/')+'.py'
        if module is sys.modules[__name__]:name='scripts/pr122_customer_release.py'
        need(name in files and request.read_bytes(module.__file__,protected=True,code=True)==files[name],
             'WORKFLOW_ENTRY_SOURCE_DRIFT')
    # No caller-supplied operations/commands/modules reach the execution route.
    # Original workflow_apply reopens the protected inputs and rechecks their
    # signed hashes under its original shared lock before admitting any attempt.
    return workflow_apply(folder,comment,plan_value)


def workflow_request(folder,observations):
    """Non-executable local review document; no root reads, locks or mutations."""
    from scripts import pr122_customer_workflow_request as request
    manifest,raw=request.read_review_source(folder)
    value={} if observations is None else request.read_json(observations)
    return request.make_request(manifest,raw,value)


def apply(folder,comment):
    # Lock original website/Nginx mutation boundary, shared with showcase install.
    import fcntl
    lock=private_path(LOCK);fd=os.open(lock,os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW,0o600)
    with os.fdopen(fd,'w') as stream:
        fcntl.flock(stream,fcntl.LOCK_EX|fcntl.LOCK_NB)
        from scripts import pr122_customer_resume as resume
        if os.path.lexists(STATE/TXN):
            # Only a newly admitted V2 transaction can enter this branch.
            return resume.apply_locked(sys.modules[__name__],folder,comment,lock_fd=stream.fileno())
        observed=plan(folder);need(not deployment.is_login(observed),'LOGIN_WHOLE_WORKFLOW_ENTRY_REQUIRED');approval=gate(comment,observed)
        need(approval.get('attempt_policy')!='CONTROLLED_WHOLE_WEBSITE_V3','WHOLE_WORKFLOW_ENTRY_REQUIRED')
        if approval.get('attempt_policy')==resume.POLICY:
            return resume.apply_locked(sys.modules[__name__],folder,comment,observed,approval,lock_fd=stream.fileno())
        attempts=Attempts(STATE,TXN,approval,comment,observed,atomic_json,CONFIG)
        try:
            manifest,raw,files=source(folder)
            need(plan_without_absence(observed)==observed,'ACTIVATION_DRIFT')
            gate(comment,observed)
        except BaseException as error:
            safe=isinstance(error,Denied) and str(error) in SAFE_ERRORS
            attempts.finish('SAFE_PREACTIVATION_FAILURE' if safe else 'HOLD_UNKNOWN_OR_PARTIAL', str(error) if safe else type(error).__name__)
            raise
        # From this point any interruption is unknown/partial and never retried.
        # The durable STARTED_UNKNOWN ledger also fences process death here.
        txn=STATE/TXN;txn.mkdir(mode=0o700)
        receipt={'state':'INSTALLING','attempt_id':attempts.row['attempt_id'],'attempt_number':attempts.row['number'],'approval_comment':comment,'approval':approval,'plan':observed,'owned':{},'completed':[],'intent':None}
        def save():atomic_json(txn/'receipt.json',receipt)
        save();old=HTTPS.read_bytes();secure_write(txn/'https.before',old)
        try:
            # Recheck process/source drift and permit after durable backup.
            need(plan_without_absence(observed)==observed,'ACTIVATION_DRIFT');gate(comment,observed)
            CODE.mkdir(mode=0o755);receipt['completed'].append('CODE_DIRECTORY');save()
            for relative,b in files.items():
                p=CODE/relative;p.parent.mkdir(mode=0o755,parents=True,exist_ok=True);receipt['owned'][str(p)]=digest(b);receipt['intent']=str(p);save();secure_write(p,b);os.chmod(p,0o644);receipt['intent']=None;save()
            receipt['owned'][str(CODE/'CUSTOMER_MANIFEST.json')]=digest(raw);receipt['intent']='MANIFEST';save();secure_write(CODE/'CUSTOMER_MANIFEST.json',raw);os.chmod(CODE/'CUSTOMER_MANIFEST.json',0o644);receipt['intent']=None;save()
            SNIPPET.parent.mkdir(mode=0o755)
            for p,b in [(SNIPPET,files['deploy/pr122-customer-center/locations.conf'])]+[(UNIT/u,files['deploy/pr122-customer-center/'+u]) for u in UNITS]:
                receipt['intent']=str(p);receipt['owned'][str(p)]=digest(b);save();secure_write(p,b);os.chmod(p,0o644);receipt['intent']=None;save()
            receipt['intent']='START_RUNTIME';save();run(['/usr/bin/systemctl','daemon-reload']);run(['/usr/bin/systemd-analyze','verify',*[str(UNIT/u) for u in UNITS]]);run(['/usr/bin/systemctl','start',UNITS[0]]);receipt['completed'].append('RUNTIME_STARTED');receipt['intent']=None;save()
            runtime_check(observed['account_uid'])
            receipt['intent']='VERIFY_PUBLICATION_WORKER';save()
            for property,expected in (('FragmentPath',str(UNIT/UNITS[3])),('DropInPaths','')):
                need(run(['/usr/bin/systemctl','show',UNITS[3],'-p',property,'--value']).decode().strip()==expected,'PUBLISHER_LOADED_UNIT_IDENTITY')
            run(['/usr/bin/systemctl','start',UNITS[3]])
            need(run(['/usr/bin/systemctl','show',UNITS[3],'-p','Result','--value']).decode().strip()=='success','PUBLISHER_REAL_START_FAILED')
            receipt['completed'].append('PUBLISHER_ROOT_TO_NONROOT_VERIFIED');receipt['intent']=None;save()
            need(time.time()<approval['expires_unix'],'APPROVAL_EXPIRED_BEFORE_NGINX')
            need(digest(HTTPS.read_bytes())==observed['previous_https_sha256'] and inventory()==observed['nginx'] and os.readlink(CURRENT)==observed['main_current'],'BEFORE_NGINX_DRIFT')
            new=old.replace(ANCHOR,INCLUDE+ANCHOR);receipt['new_https_sha256']=digest(new);receipt['intent']='NGINX_INSTALL';save()
            temp=HTTPS.with_name('pr122-customer.temporary');secure_write(temp,new);os.chmod(temp,0o644);os.replace(temp,HTTPS);receipt['completed'].append('NGINX_INSTALLED');receipt['intent']=None;save()
            run(['/usr/sbin/nginx','-t']);run(['/usr/bin/systemctl','reload','nginx']);run(['/usr/bin/systemctl','enable','--now',UNITS[2],UNITS[4],UNITS[5]])
            data=run(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','--fail','--silent','--show-error','--max-time','15','https://xuanjunai.xin/customer/center/'])
            need(digest(data)==digest(files['deploy/pr122-customer-center/ui/index.html']),'REAL_HTTPS_HTML')
            receipt['state']='HTTPS_SMOKE_PASS_AWAIT_14_REAL_ACCEPTANCE';receipt['completed'].append('HTTPS_SMOKE');save();attempts.finish(receipt['state']);return receipt
        except BaseException:
            receipt['state']='HOLD_PARTIAL';save();attempts.finish('HOLD_UNKNOWN_OR_PARTIAL');raise

def plan_without_absence(expected):
    # No new effects yet except the release receipt and its root-private backup.
    value=dict(expected);value['nginx']=inventory();value['main_current']=os.readlink(CURRENT);value['previous_https_sha256']=digest(HTTPS.read_bytes())
    for key,path in [('config_sha256',CONFIG/'config.json'),('runtime_config_sha256',CONFIG/'runtime.json'),('target_acceptance_sha256',CONFIG/'TARGET_ACCEPTANCE.json')]:value[key]=digest(path.read_bytes())
    from scripts.pr122_customer_review import trust_digest
    if 'manual_operator' in expected:
        value['manual_operator']=manual_operator(private_config(CONFIG/'config.json'))
    else:
        value['review_trust_sha256']=trust_digest(private_config(CONFIG/'INDEPENDENT_REVIEW_TRUST.json'))
    return value

def rollback():
    import fcntl
    fd=os.open(private_path(LOCK),os.O_RDWR|os.O_NOFOLLOW)
    with os.fdopen(fd,'w') as stream:
        fcntl.flock(stream,fcntl.LOCK_EX|fcntl.LOCK_NB)
        return _rollback_locked()

def _rollback_locked():
    need(os.geteuid()==0 and os.uname().nodename=='iZvt5t8tlrm8oiZ','HOST_OR_ROOT')
    txn=STATE/TXN;r=json.loads(private_path(txn/'receipt.json').read_bytes());need(r['approval']['rollback_approved'] is True and r['state']!='ROLLED_BACK','OWNED_ROLLBACK')
    old=(txn/'https.before').read_bytes();need(digest(old)==r['plan']['previous_https_sha256'] and os.readlink(CURRENT)==r['plan']['main_current'],'BACKUP_OR_MAIN_DRIFT')
    for p,h in r['owned'].items():
        if os.path.lexists(p):need(private_path(p).is_file() and digest(Path(p).read_bytes())==h,'OWNED_FILE_DRIFT')
    current=HTTPS.read_bytes();need(digest(current) in (r['plan']['previous_https_sha256'],r.get('new_https_sha256')),'HTTPS_FOREIGN_DRIFT')
    # Original Nginx files other than our one source must be unchanged.
    observed=inventory()['files'];oldmap=r['plan']['nginx']['files']
    for p,h in oldmap.items():
        if p!=str(HTTPS):need(observed.get(p)==h,'FOREIGN_NGINX_DRIFT')
    need(set(observed).issubset(set(oldmap)|{str(SNIPPET)}),'FOREIGN_NGINX_ADDITION')
    for unit in (UNITS[2],UNITS[4],UNITS[5]):
        target='sockets.target.wants' if unit.endswith('.socket') else 'timers.target.wants'
        enable=UNIT/target/unit
        if os.path.lexists(enable):need(enable.is_symlink() and enable.lstat().st_uid==0 and os.readlink(enable)==str(UNIT/unit),'FOREIGN_TRIGGER_ENABLE')
        if str(UNIT/unit) in r['owned'] and (UNIT/unit).exists():run(['/usr/bin/systemctl','disable','--now',unit])
    if str(UNIT/UNITS[3]) in r['owned'] and (UNIT/UNITS[3]).exists():run(['/usr/bin/systemctl','stop',UNITS[3]])
    if str(UNIT/UNITS[0]) in r['owned'] and (UNIT/UNITS[0]).exists():run(['/usr/bin/systemctl','stop',UNITS[0]])
    if digest(current)!=digest(old):
        temp=HTTPS.with_name('pr122-customer.rollback');secure_write(temp,old);os.chmod(temp,0o644);os.replace(temp,HTTPS);run(['/usr/sbin/nginx','-t']);run(['/usr/bin/systemctl','reload','nginx'])
    for path in list(r['owned']):
        p=Path(path)
        if not str(p).startswith(str(CODE)+'/') and p.exists():p.unlink()
    run(['/usr/bin/systemctl','daemon-reload'])
    # Code, private project data, keys and all receipts retained, never restore an
    # old account DB or resurrect revoked grants as part of binary rollback.
    r['state']='ROLLED_BACK';r['private_data_preserved']=True;r['real_browser']='PENDING';atomic_json(txn/'receipt.json',r);return r

def main():
    os.umask(0o022)
    ap=argparse.ArgumentParser()
    ap.add_argument('action',choices=('plan','apply','rollback','workflow-apply','workflow-request'))
    ap.add_argument('--source');ap.add_argument('--approval',type=int);ap.add_argument('--observations')
    a=ap.parse_args()
    if a.action in ('workflow-apply','workflow-request') and not a.source:ap.error('--source is required')
    if a.action=='workflow-apply' and (a.approval is None or a.approval<=0):ap.error('--approval must be positive')
    if a.action!='workflow-request' and a.observations is not None:ap.error('--observations is review-only')
    if a.action=='workflow-request' and a.approval is not None:ap.error('a request cannot carry approval')
    from scripts.pr122_customer_resume import Stopped
    from scripts.pr122_customer_workflow import WorkflowStopped
    try:
        if a.action=='workflow-apply':result=workflow_entry(a.source,a.approval)
        elif a.action=='workflow-request':result=workflow_request(a.source,a.observations)
        else:result=plan(a.source) if a.action=='plan' else apply(a.source,a.approval) if a.action=='apply' else rollback()
    except Stopped as error:
        print(json.dumps(error.report,ensure_ascii=False));raise SystemExit(2) from None
    except WorkflowStopped as error:
        print(json.dumps(error.summary,ensure_ascii=False));raise SystemExit(2) from None
    print(json.dumps(result,ensure_ascii=False))
if __name__=='__main__':main()
