"""Offline regression using the original login checkout and a disposable copy."""
from pathlib import Path
import hashlib
import shutil
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parents[1]
ORIGINAL = SOURCE / 'original-login'
DELTA = (
    'scripts/pr122_customer_changes.py', 'scripts/pr122_customer_geo.py',
    'scripts/pr122_customer_geo_search.py', 'scripts/pr122_customer_geo_site.py',
    'scripts/pr122_customer_geo_public.py',
    'scripts/pr122_customer_ops.py', 'scripts/pr122_customer_http.py',
    'scripts/pr122_customer_profile.py', 'deploy/pr122-customer-center/ui/app.js',
    'deploy/pr122-customer-center/geo-brand-starter.json',
    'deploy/pr122-customer-center/xuanjun-customer-geo.service',
    'deploy/pr122-customer-center/xuanjun-customer-geo.timer',
)
LOGIN = ('tests.test_pr122_customer_login_profile',
         'tests.test_pr122_customer_login_mail_provider_entry',
         'tests.test_pr122_customer_http')

def digest(root):
    return {p.relative_to(root).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
            for p in root.rglob('*') if p.is_file()}

def run(root, stage, *names):
    print('GEO_REHEARSAL',stage,flush=True)
    subprocess.run([sys.executable,'-B','-m','unittest',*names],cwd=root,check=True)

def main():
    with tempfile.TemporaryDirectory() as directory:
        root=Path(directory)
        for folder in ('scripts','tests','tools','deploy/pr122-customer-center'):
            shutil.copytree(ORIGINAL/folder,root/folder)
        baseline=digest(root)
        run(root,'original',*LOGIN)
        changed=DELTA+('tests/test_pr122_customer_geo.py','tests/test_pr122_customer_geo_versions.py',
                       'tests/fixtures/geo-xuanjun-questions-v2.json')
        try:
            for name in changed:
                (root/name).parent.mkdir(parents=True,exist_ok=True)
                shutil.copy2(SOURCE/name,root/name)
            upgraded=digest(root)
            for name in DELTA:
                print('GEO_FILE',name,baseline.get(name,'absent'),upgraded[name],flush=True)
            run(root,'upgraded-login',*LOGIN)
            run(root,'upgraded-geo','tests.test_pr122_customer_geo','tests.test_pr122_customer_geo_versions')
        finally:
            for name in reversed(changed):
                if name in baseline:
                    shutil.copy2(ORIGINAL/name,root/name)
                else:
                    (root/name).unlink(missing_ok=True)
            if digest(root)!=baseline:
                raise RuntimeError('original login source differs after rollback')
            run(root,'restored-login',*LOGIN)
            print('GEO_REHEARSAL restored all original source bytes',flush=True)

if __name__=='__main__':
    main()
