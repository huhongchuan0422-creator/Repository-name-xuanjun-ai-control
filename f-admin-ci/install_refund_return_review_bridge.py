"""Install the original return-review methods without opening a payment route."""
import ast
import contextlib
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
from urllib.request import urlopen

UNIT = 'xuanjun-community-f-0130.service'
HEALTH = 'https://uk.wenwenwenyiyiyi.work/community-f-0130/community/health'
SLOT = Path('/home/admin/f-0130-test-slot')
ARCHIVE = Path('/var/lib/xj-f-refund-return-review')


def methods(source):
    original, = (node for node in ast.parse(source).body
                 if isinstance(node, ast.ClassDef) and node.name == 'RefundRequests')
    return original, {node.name: node for node in original.body if isinstance(node, ast.FunctionDef)}


def make_candidate(source, known):
    _, prior = methods(source)
    _, approved = methods(known)
    assert 'platform_return_required' not in prior and {'review', 'directory', 'execute'} <= prior.keys()
    before = source.splitlines(keepends=True)
    prior_review = prior['review']
    approved_lines = known.splitlines(keepends=True)
    injected = ''.join(''.join(approved_lines[approved[name].lineno-1:approved[name].end_lineno])+'\n'
                       for name in ('platform_return_required','review'))
    before[prior_review.lineno-1:prior_review.end_lineno] = [injected]
    candidate = ''.join(before)
    nodes = ast.parse(candidate)
    execute, = [node for node in ast.walk(nodes) if isinstance(node, ast.FunctionDef) and node.name == 'execute']
    stored = [node for node in ast.walk(execute) if isinstance(node, ast.Assign) and
              any(isinstance(target, ast.Name) and target.id=='consumed' for target in node.targets)]
    original_query, = stored
    assert 'COMMUNITY_REFUND_APPLICATION_EXECUTION' in ast.unparse(original_query)
    lines = candidate.splitlines(keepends=True)
    prefix = ' ' * original_query.col_offset
    lines[original_query.end_lineno:original_query.end_lineno] = [
        prefix + "if consumed is None and self.platform_return_required(g, record) and 'return_received_at' not in record:\n",
        prefix + "    raise PermissionError('RETURN_RECEIPT_REQUIRED_BEFORE_REFUND')\n",
    ]
    result = ''.join(lines)
    compile(result, 'refund-return-candidate', 'exec')
    return result


def isolated(candidate):
    cls, _ = methods(candidate)
    env = {'valid_id': lambda value: isinstance(value,str) and re.fullmatch('[a-z0-9-]+',value),
           'notify': lambda *_: None}
    exec(compile(ast.Module(body=[cls],type_ignores=[]),'isolated-refund-review','exec'),env)
    scope = dict(tenant_id='fixture',merchant_id='platform-love-mall',store_id='platform-love-mall')
    grants = dict(project='fixture',scope=scope,user_id='reviewer',role='PLATFORM_OWNER')
    data = dict(application_id='app',scope=scope,project='fixture',user_id='buyer',
                reference='order',status='SUBMITTED',revision=1)
    order = dict(mall_payment_binding=True,fulfillment_state='COMPLETED')
    audit=[]
    def save(_scope,_project,_actor,kind,_key,value,updated):
        assert kind=='REFUND_APPLICATION' and updated
        data.update(value)
    fixture = SimpleNamespace(center=SimpleNamespace(tx=contextlib.nullcontext,now=lambda:1,audit=lambda *item:audit.append(item)),
                is_platform_mall=lambda p,s:p=='fixture' and s==scope,
                _read=lambda s,p,k,r: order.copy() if k=='ORDER' else data.copy(),_save=save)
    service=env['RefundRequests'](fixture)
    basic=dict(application_id='app',expected_revision=1)
    try:
        service.review(grants,'refund_decide',dict(basic,decision='APPROVED',opinion='test'))
    except PermissionError as error:
        assert str(error)=='RETURN_RECEIPT_REQUIRED_BEFORE_REFUND'
    else:
        raise AssertionError('RETURN_PRECONDITION_NOT_ENFORCED')
    assert service.review(grants,'mall_return_approve',dict(basic,return_instructions='test'))['status']=='AWAITING_RETURN'
    assert service.review(grants,'mall_return_receive',dict(basic,expected_revision=2))['status']=='APPROVED'
    assert len(audit)==2 and not hasattr(fixture,'mall_refund_actions')
    print('F_PORTAL_CONTROLLER_HELPER isolated_return_received_waiting_refund_1',flush=True)



def bridge_candidate(installed, approved):
    # The authorized mall bridge is the extension point. Keep native package
    # source and original payment execution intact.
    _, methods_approved = methods(approved)
    lines = approved.splitlines(keepends=True)
    methods_text = ''.join(''.join(lines[methods_approved[name].lineno-1:methods_approved[name].end_lineno])+'\n'
                           for name in ('platform_return_required','review'))
    helper = (
        "\n\ndef _f_original_return_review_service(commerce):\n"
        "    from scripts.community_refund_requests import RefundRequests\n"
        "    from scripts.community_merchant_contract import valid_id\n"
        "    from scripts.community_customer_profile import notify\n"
        "    class ReturnReview(RefundRequests):\n"
        + ''.join('    '+line if line.strip() else line for line in methods_text.splitlines(keepends=True))
        + "    return ReturnReview(commerce)\n"
    )
    for name in ('_f_platform_read_refund_applications','_f_platform_review_refund_application'):
        tree=ast.parse(installed)
        handler, = [node for node in tree.body if isinstance(node,ast.FunctionDef) and node.name==name]
        prior=ast.get_source_segment(installed,handler)
        old='refunds = RefundRequests(binding.application.commerce)'
        assert prior.count(old)==1
        after=prior.replace(old,'refunds = _f_original_return_review_service(binding.application.commerce)',1)
        installed=installed.replace(prior,after,1)
    return installed+helper

def service_pid():
    return int(subprocess.check_output(['/usr/bin/systemctl','show','-p','MainPID','--value',UNIT],timeout=8))


def ready():
    for _ in range(10):
        try:
            with urlopen(HEALTH,timeout=2) as response:
                if response.status==200:return True
        except OSError:
            time.sleep(.4)
    return False


def replace(target,blob,metadata):
    fd,tmp=tempfile.mkstemp(prefix='.f-refund-return-',dir=target.parent)
    try:
        with os.fdopen(fd,'wb') as out:
            os.fchmod(out.fileno(),stat.S_IMODE(metadata.st_mode))
            os.fchown(out.fileno(),metadata.st_uid,metadata.st_gid)
            out.write(blob);out.flush();os.fsync(out.fileno())
        os.replace(tmp,target)
    finally:
        Path(tmp).unlink(missing_ok=True)


def restart():
    subprocess.run(['/usr/bin/systemctl','restart',UNIT],check=True,capture_output=True,timeout=24)
    assert ready()


def main():
    mode, source_path=sys.argv[1:]
    assert mode in ('verify','release')
    proc=Path('/proc')/str(service_pid())
    root=(proc/'cwd').resolve()
    assert SLOT in root.parents or root==SLOT
    original=(root/'scripts/community_refund_requests.py')
    assert original.is_file() and original.resolve()==original
    target=Path('/home/admin/f-0130-test-slot/mall-preflight-NTuLpI/community_mall_settings_bridge.py')
    assert target.is_file() and target.resolve()==target
    metadata=target.stat()
    assert stat.S_ISREG(metadata.st_mode) and metadata.st_nlink==1
    before=target.read_bytes()
    source=Path(source_path).read_text()
    isolated(make_candidate(original.read_text(),source))
    candidate=bridge_candidate(before.decode(),source)
    compile(candidate,str(target),'exec')
    if mode=='verify':
        return
    ARCHIVE.mkdir(mode=0o700,exist_ok=True)
    assert ARCHIVE.resolve()==ARCHIVE and ARCHIVE.stat().st_uid==0 and ARCHIVE.stat().st_mode&0o777==0o700
    import fcntl
    with (ARCHIVE/'release.lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        assert target.read_bytes()==before and ready()
        backup=Path(tempfile.mkdtemp(dir=ARCHIVE,prefix='return-'))/target.name
        with backup.open('xb') as out:
            os.fchmod(out.fileno(),0o600);out.write(before);out.flush();os.fsync(out.fileno())
        assert backup.read_bytes()==before
        after=candidate.encode()
        try:
            replace(target,after,metadata)
            restart()
            assert target.read_bytes()==after
            assert 'def _f_original_return_review_service(' in target.read_text()
        except BaseException:
            assert target.read_bytes()==after
            replace(target,before,metadata)
            restart()
            assert target.read_bytes()==before
            raise
    print('F_PORTAL_CONTROLLER_HELPER refund_return_review_installed_1',flush=True)


try:
    main()
except Exception as error:
    trace=error.__traceback__
    while trace.tb_next:trace=trace.tb_next
    print('F_ASSEMBLY_PHASE HANDOFF RuntimeError',trace.tb_lineno,flush=True)
    raise SystemExit(1) from None
