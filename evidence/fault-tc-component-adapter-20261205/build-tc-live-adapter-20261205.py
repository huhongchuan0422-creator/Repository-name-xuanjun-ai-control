"""Build against the frozen TC before-image only; no runtime or ledger access."""
import ast
import datetime
import difflib
import hashlib
import json
import pathlib
import subprocess
import tarfile
import tempfile

base = pathlib.Path(__file__).resolve().parent
archive = base.parent / 'fi-public-receipts-20261205/TC-COMPONENT-LIVE-PREIMAGES-0842.tar.gz'
expected = '9c1785c0ad18d86d55ddeffd8f5d04cbd8d7e979ca44cf716eea2b2da628ca30'
assert hashlib.sha256(archive.read_bytes()).hexdigest() == expected
out = base / 'tc-component-live-adapter-20261205T0859'
(out / 'payload/scripts').mkdir(parents=True, exist_ok=True)
with tarfile.open(archive) as t:
    before = {name: t.extractfile('live-before/scripts/' + name).read()
              for name in ('task_supervisor.py', 'task_supervisor_runtime.py', 'task_center_app.py')}
    handoff = json.loads(t.extractfile('HANDOFF-5F9.json').read())
approved = base / 'isolate-install-handoff-20261204T1942/payload/scripts'

def functions(raw):
    text = raw.decode()
    tree = ast.parse(text)
    found = {}
    def walk(body, prefix=''):
        for n in body:
            if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef)):
                found[prefix + n.name] = n
            elif isinstance(n, ast.ClassDef):
                walk(n.body, prefix + n.name + '.')
    walk(tree.body)
    return found

def segment(raw, n):
    return b''.join(raw.splitlines(keepends=True)[n.lineno-1:n.end_lineno])

original = before['task_supervisor.py']
reference = (approved / 'task_supervisor.py').read_bytes()
a, z = functions(original), functions(reference)
selected = ['Supervisor.due_outbox', 'Supervisor.outbox_result']
lines = original.splitlines(keepends=True)
for key in sorted(selected, key=lambda k: a[k].lineno, reverse=True):
    lines[a[key].lineno-1:a[key].end_lineno] = segment(reference, z[key]).splitlines(keepends=True)
after = {'task_supervisor.py': b''.join(lines),
         'task_supervisor_runtime.py': (approved / 'task_supervisor_runtime.py').read_bytes(),
         'fault_intake.py': (approved / 'fault_intake.py').read_bytes()}
assert hashlib.sha256(before['task_supervisor_runtime.py']).hexdigest() == 'ad4805b3a5482e71ef6288107d1cc68dd11ad725cb286eadfac7c8406000bf09'
# Outside the two function spans, the actual supervisor is byte-identical.
def without(raw, names):
    nodes = functions(raw)
    ls = raw.splitlines(keepends=True)
    for key in sorted(names, key=lambda k: nodes[k].lineno, reverse=True):
        n = nodes[key]
        ls[n.lineno-1:n.end_lineno] = [b'# SELECTED_ORIGINAL_FAULT_DELTA\n']
    return b''.join(ls)
assert without(original, selected) == without(after['task_supervisor.py'], selected)
assert segment(original, a['Supervisor.renew_development_authority']) == segment(
    after['task_supervisor.py'], functions(after['task_supervisor.py'])['Supervisor.renew_development_authority'])
oldr, newr = functions(before['task_supervisor_runtime.py']), functions(after['task_supervisor_runtime.py'])
runtime_changed = [k for k in oldr if ast.dump(oldr[k], include_attributes=False) !=
                   ast.dump(newr[k], include_attributes=False)]
assert set(runtime_changed) == {'tick', 'CorrectionObserver.tick'}
assert set(newr) - set(oldr) == {'CorrectionObserver.fault_intake_recovery'}
sha = lambda raw: hashlib.sha256(raw).hexdigest()
patch = []
records = []
for name, raw in after.items():
    ast.parse(raw)
    compile(raw, name, 'exec')
    (out / 'payload/scripts' / name).write_bytes(raw)
    old = before.get(name, b'')
    patch.extend(difflib.unified_diff(old.decode().splitlines(keepends=True),
                  raw.decode().splitlines(keepends=True),
                  fromfile='a/scripts/' + name if name in before else '/dev/null',
                  tofile='b/scripts/' + name))
    records.append({'path': 'scripts/' + name,
                    'before_sha256': sha(old) if name in before else None,
                    'after_sha256': sha(raw), 'size': len(raw),
                    'direction': 'MOD' if name in before else 'ADD'})
patchfile = out / 'tc-component-live-adapter.patch'
patchfile.write_text(''.join(patch))
with tempfile.TemporaryDirectory(prefix='fi-apply-preimage-') as d:
    d = pathlib.Path(d)
    (d / 'scripts').mkdir()
    for name, raw in before.items():
        (d / 'scripts' / name).write_bytes(raw)
    check = subprocess.run(['git', 'apply', '--check', str(patchfile)], cwd=d,
                           capture_output=True, text=True)
    assert check.returncode == 0, check.stderr
    apply = subprocess.run(['git', 'apply', str(patchfile)], cwd=d,
                           capture_output=True, text=True)
    assert apply.returncode == 0, apply.stderr
    for name, raw in after.items():
        assert (d / 'scripts' / name).read_bytes() == raw
    assert (d / 'scripts/task_center_app.py').read_bytes() == before['task_center_app.py']
manifest = {'built_at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'operation_ref': handoff['operation_ref'], 'before_archive_sha256': expected,
    'base_release': handoff['current_preflight']['current_release'],
    'base_source_commit': '65e3c53d2135b18f1521fae09581eb7ecb1c2deb',
    'component_source_commit': '1ff495a033121c03f5c73b7bbc2bdf537a2b18bc',
    'recovery_source_commit': '6770a98e6c85f83dc19640e3c712349b3e48c890',
    'files': records, 'unchanged_app_sha256': sha(before['task_center_app.py']),
    'renew_development_authority_preserved_sha256': sha(segment(original, a['Supervisor.renew_development_authority'])),
    'supervisor_changed_methods': selected,
    'supervisor_all_other_bytes_unchanged': True,
    'runtime_changed_functions': runtime_changed,
    'runtime_added_functions': ['CorrectionObserver.fault_intake_recovery'],
    'ast_compile': 'PASSED', 'git_apply_check_exit': check.returncode,
    'git_apply_exact_result': True, 'app_unchanged': True,
    'patch_sha256': sha(patchfile.read_bytes()),
    'tests_or_fixtures_rerun': False, 'live_mutation': False,
    'joint_acceptance': 'FOLLOW_ORIGINAL_TC_TASK_NOT_SEPARATE_FI_RETEST'}
(out / 'ADAPTER-MANIFEST.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+chr(10))
print(json.dumps(manifest, ensure_ascii=False, indent=2))
