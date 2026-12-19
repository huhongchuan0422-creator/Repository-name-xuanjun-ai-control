#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import gzip,hashlib,io,json,os,subprocess,tarfile,tempfile
from pathlib import Path
def sha(b): return hashlib.sha256(b).hexdigest()
def enc(a): return json.dumps(a,sort_keys=True).encode()
b=Path('/var/www/wenwenwenyiyiyi.work')
old=b/'releases/pr122-orbit21-e0ea8925-r2'
assert (b/'current').resolve()==old
pub=Path('/usr/local/libexec/pr122_website_release.py')
assert sha(pub.read_bytes())=='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895'
name='pr122-locale21-43a4d9ebbf28'

import zipfile,re
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-43a4d9ebbf28a438c5d5504dda67bc70949851c390088140d355dbb3ad216ed4.zip')
assert p.resolve()==p and sha(p.read_bytes())=='43a4d9ebbf28a438c5d5504dda67bc70949851c390088140d355dbb3ad216ed4'
q=zipfile.ZipFile(p)
meta=json.loads(q.read('delta.json'))
assert meta['baseline']==old.name
targets={r['path']:r for r in meta['files']}
assert len(targets)==len(meta['files']) and len(q.namelist())==len(targets)+1
assert all(re.fullmatch('[a-z0-9./-]+',k) and not k.startswith(('/','global-orbit/','customer/','api/','delivery/','downloads/','en/downloads/')) and '..' not in k for k in targets)

import shutil
prior=Path('/var/lib/xj-cloud-release-intake')/name
source=prior/'source.tar.gz'
pin=json.loads((prior/'bundle/source-pin.json').read_bytes())
rows=json.loads((prior/'bundle/candidate-manifest.json').read_bytes())['files']
assert sum(r['size'] for r in rows)+268435456<shutil.disk_usage(b).free
assert json.loads((b/'transactions'/(name+'.json')).read_bytes())['state']=='ROLLED_BACK'
assert pin['overlay_baselines']=={}
name+='-r3'
w=prior.with_name(name);w.mkdir(mode=0o700)
bundle=w/'bundle';bundle.mkdir(mode=0o700)
edits={'zh-cn/projects/geo-growth/index.html': ['bffa28ac24cf3481fb09bd29ff8b457c2a40ce9638fbbda7ee420beee2c0e615', '0ea62f7de4c8a7bf2d62c252645f8ca6961e26b9daa9b2b1da1b9a1ae40c6d75', ['玄钧AI新的 GEO 智能增长工作台帮助品牌团队核查 AI 搜索回答。团队可以从一个客户问题出发，查看 AI 的原回答和引用链接，找出官网需要补充的内容。当前可查看 V7 工作台演示。', '演示从填写品牌名称和官网开始，依次展示诊断、内容优化和效果评估。在线采样需要项目权限和已接入的搜索服务。', '怎样核实 AI 是否引用了我的官网？', '先在原回答中找到引用链接，核对域名，再打开对应页面，检查正文能否支持回答里的说法。官网更新后，用相同问题、语言、地区和模型复测，比较两次回答及来源。订阅演示仅供体验，实际引用由搜索服务决定。']], 'en/projects/geo-growth/index.html': ['ac65cf3b6e7a1253d0e2df6ec92ae54aefa1fc114db0de4a063d54ad14cd6a48', '47bb4c1421c47efa357319f09cf5454aff2bb42e7cc8eecc278199016c52be8a', ['The GEO growth workspace from 玄钧AI新 helps brand teams check AI search answers. Start with a customer question, review the original answer and its citations, and identify information missing from your website. Explore the V7 demo.', 'The demo starts with a brand name and website, then walks through diagnosis, content updates and comparison. Live sampling requires project access and a connected search service.', 'How can I verify whether an AI answer cites my website?', 'Find the citation in the original answer, check its domain and open the page to see whether the text supports the claim. After updating your website, repeat the same question with the same language, region and model. Compare both answers and their sources. The subscription demo is for evaluation only. Search services decide which pages to cite.']]}
for r in rows:
    k=r['path']
    oldfile=old/'public'/k
    before=sha(oldfile.read_bytes()) if oldfile.exists() else None
    if k not in targets:
        assert before==r['sha256']
        continue
    assert targets[k]['before']==before and targets[k]['sha256']==r['sha256']
    if k not in edits:continue
    orig,new,c=edits[k]
    assert r['sha256']==orig
    html=q.read('public/'+k).decode()
    html=re.sub(r'<p class="lede">[^<]*</p>',lambda m:'<p class="lede">'+c[0]+'</p>',html)
    it=iter([None,c[1],c[3]])
    def change(m):
        t=next(it)
        return '<p class="note">'+t+'</p>' if t else m[0]
    html=re.sub(r'<p class="note">[^<]*</p>',change,html)
    html=re.sub(r'<h2>[^<]*</h2><p>[^<]*</p>',lambda m:'<h2>'+c[2]+'</h2>',html)
    content=html.encode()
    assert sha(content)==new
    r.update(size=len(content),sha256=new)
    pin['overlay_baselines'][k]=orig
    dest=bundle/'overlay/public'/k
    dest.parent.mkdir(mode=0o700,parents=True)
    dest.write_bytes(content)
assert len(pin['overlay_baselines'])==2 and (b/'current').resolve()==old
data={'candidate-manifest.json':enc(dict(schema_version=2,files=rows)),'source-pin.json':enc(pin)}
for k,v in data.items(): (bundle/k).write_bytes(v)
manifest=enc(dict(schema_version=2,files=[dict(path=k,size=len(v),sha256=sha(v)) for k,v in data.items()]))
(bundle/'PACKAGE_MANIFEST.json').write_bytes(manifest)
args=['/usr/bin/python3','-B',str(pub),'prepare','--webroot-base',str(b),'--release-id',name,'--transaction-id',name,'--bundle',str(bundle),'--source-archive',str(source),'--approved-package-manifest-sha256',sha(manifest)]
r=subprocess.run(args,capture_output=True,text=True)
if r.returncode: raise SystemExit((r.stderr or 'PREPARE_FAILED')[-500:])
assert json.loads(r.stdout)['state']=='PREPARED'
PY
