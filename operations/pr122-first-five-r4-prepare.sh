#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,subprocess,tempfile
from pathlib import Path
def sha(p):
    h=hashlib.sha256()
    with p.open('rb') as f:
        for block in iter(lambda:f.read(1024*1024),b''): h.update(block)
    return h.hexdigest()
def require(ok,why):
    if not ok: raise SystemExit(why)
src=Path('/var/lib/xj-shanghai-publish/runner/pr122-first-five-x9y1i1e4')
base=Path('/var/www/wenwenwenyiyiyi.work')
current=base/'releases/pr122-website-domain-brand-20261212-01'
require((base/'current').resolve()==current,'CURRENT_DRIFT')
publisher=Path('/usr/local/libexec/pr122_website_release.py')
require(sha(publisher)=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895','PUBLISHER_DRIFT')
old=src/'bundle/candidate-manifest.json'
require(sha(old)=='5998816b2b36687fabdc19ff5bc8e6b2680856f0f5c2d84c4c0996b189698052','CANDIDATE_MANIFEST_DRIFT')
candidate=json.loads(old.read_bytes())
expected={r['path']:r['sha256'] for r in candidate['files']}
names=["capabilities/approval-task-routing.html","capabilities/approval-task-routing/index.html","capabilities/customer-consulting-followup.html","capabilities/customer-consulting-followup/index.html","capabilities/periodic-report-alerts.html","capabilities/periodic-report-alerts/index.html","downloads/index.html","en/capabilities/approval-task-routing.html","en/capabilities/approval-task-routing/index.html","en/capabilities/customer-consulting-followup.html","en/capabilities/customer-consulting-followup/index.html","en/capabilities/periodic-report-alerts.html","en/capabilities/periodic-report-alerts/index.html","en/downloads/index.html","en/guides/buying-fees.html","en/guides/buying-fees/index.html","en/guides/integration-use.html","en/guides/integration-use/index.html","en/index.html","en/marketplace/index.html","en/projects/geo-growth/index.html","en/solutions/customer-service-sales.html","en/solutions/customer-service-sales/index.html","en/solutions/data-observation.html","en/solutions/data-observation/index.html","en/solutions/enterprise-workflow.html","en/solutions/enterprise-workflow/index.html","guides/buying-fees.html","guides/buying-fees/index.html","guides/integration-use.html","guides/integration-use/index.html","index.html","marketplace/index.html","sitemap.xml","solutions/customer-service-sales.html","solutions/customer-service-sales/index.html","solutions/data-observation.html","solutions/data-observation/index.html","solutions/enterprise-workflow.html","solutions/enterprise-workflow/index.html","zh-cn/capabilities/approval-task-routing.html","zh-cn/capabilities/approval-task-routing/index.html","zh-cn/capabilities/customer-consulting-followup.html","zh-cn/capabilities/customer-consulting-followup/index.html","zh-cn/capabilities/periodic-report-alerts.html","zh-cn/capabilities/periodic-report-alerts/index.html","zh-cn/guides/buying-fees.html","zh-cn/guides/buying-fees/index.html","zh-cn/guides/integration-use.html","zh-cn/guides/integration-use/index.html","zh-cn/index.html","zh-cn/marketplace/index.html","zh-cn/projects/geo-growth/index.html","zh-cn/solutions/customer-service-sales.html","zh-cn/solutions/customer-service-sales/index.html","zh-cn/solutions/data-observation.html","zh-cn/solutions/data-observation/index.html","zh-cn/solutions/enterprise-workflow.html","zh-cn/solutions/enterprise-workflow/index.html"]
before=[]
live={}
for f in (current/'public').rglob('*'):
    require(not f.is_symlink(),'LIVE_LINK')
    if f.is_file(): live[f.relative_to(current/'public').as_posix()]=sha(f)
for n in names: before.append(n+' '+live.get(n,''))
require(hashlib.sha256('\n'.join(before).encode()).hexdigest()=="b94758303234c759ea1261e961cd0a1e2d4acfb3c3d2a35089e9e34d1717a5de",'DELTA_PREIMAGE_DRIFT')
require({k:v for k,v in expected.items() if k not in names}=={k:v for k,v in live.items() if k not in names},'UNCHANGED_TREE_DRIFT')
root=Path(tempfile.mkdtemp(prefix='pr122-first-five-',dir='/var/lib/xj-cloud-release-intake'))
source=root/'source.tar.gz'
with (src/'source.tar.gz').open('rb') as i,source.open('xb') as o:
    import shutil
    shutil.copyfileobj(i,o)
require(sha(source)=='0946f084cb3062d944d9641fe60a5e67d7b9faf8d87ce298b7ffac30161c8763','SOURCE_DRIFT')
bundle=root/'bundle';bundle.mkdir(mode=0o700)
for row in candidate['files']: row.update(uid=0,gid=0)
def enc(x): return json.dumps(x,sort_keys=True).encode()
inputs={'candidate-manifest.json':enc(candidate),'source-pin.json':enc({'schema_version':2,'source_archive_sha256':sha(source),'source_archive_size':source.stat().st_size,'overlay_baselines':{}})}
for n,data in inputs.items(): (bundle/n).write_bytes(data)
package=enc({'schema_version':2,'files':[{'path':n,'size':len(v),'sha256':hashlib.sha256(v).hexdigest()} for n,v in inputs.items()]})
(bundle/'PACKAGE_MANIFEST.json').write_bytes(package)
require((base/'current').resolve()==current,'CURRENT_DRIFT')
command=['/usr/bin/python3','-B',str(publisher),'prepare','--webroot-base',str(base),'--transaction-id','pr122-first-five-be9b5c17-r4','--release-id','pr122-first-five-be9b5c17-r4','--bundle',str(bundle),'--source-archive',str(source),'--approved-package-manifest-sha256',hashlib.sha256(package).hexdigest()]
p=subprocess.run(command,capture_output=True,text=True)
if p.returncode: raise SystemExit((p.stdout+p.stderr)[-1000:])
print('PRODUCTION_PREPARED',json.loads(p.stdout)['state'])
PY
