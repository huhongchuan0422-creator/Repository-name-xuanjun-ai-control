#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,stat,subprocess,tempfile,time,urllib.error,urllib.request
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-first-five-be9b5c17-r4'
prior=base/'releases/pr122-website-domain-brand-20261212-01'
target=base/'releases'/name
receipt=base/'transactions'/(name+'.json')
publisher=Path('/usr/local/libexec/pr122_website_release.py')
if (base/'current').resolve()!=prior or json.loads(receipt.read_bytes())['state']!='PREPARED': raise SystemExit(41)
if hashlib.sha256(publisher.read_bytes()).hexdigest()!='7253f3b86a6ad17dadc85c26deda17a5ccaaa8f76c65da21572be39658993895': raise SystemExit(42)
fd=os.open('/tmp/pr122-first-five-r4-cutover-events.jsonl',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
log=os.fdopen(fd,'w',buffering=1)
def note(stage,**info):
    log.write(json.dumps(dict(stage=stage,**info),sort_keys=True)+'\n')
    log.flush();os.fsync(log.fileno())
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
plans=Path('/var/lib/xj-cloud-release-intake/pr122-download-exact-ibuh_536')
before=(plans/'vhost.before').read_bytes()
after=(plans/'vhost.after').read_bytes()
if hashlib.sha256(before).hexdigest()!='64c93aaa5e47ccf01c415e52a8c312d36465db19da0cc8c1b96aff3d74db6016' or hashlib.sha256(after).hexdigest()!='68cebf4b4462bfe70cdd1b277afa44887ab1b904edea3d21519c8ad36d356ed5': raise SystemExit(45)
def set_conf(expected,new):
    info=conf.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid!=0 or conf.read_bytes()!=expected: raise RuntimeError('CONFIG_DRIFT')
    fd,tmp=tempfile.mkstemp(prefix='.pr122-download-',dir=conf.parent)
    try:
        with os.fdopen(fd,'wb') as o:
            os.fchmod(o.fileno(),stat.S_IMODE(info.st_mode));os.fchown(o.fileno(),info.st_uid,info.st_gid)
            o.write(new);o.flush();os.fsync(o.fileno())
        if conf.read_bytes()!=expected: raise RuntimeError('CONFIG_DRIFT')
        os.replace(tmp,conf)
        d=os.open(conf.parent,os.O_DIRECTORY)
        try: os.fsync(d)
        finally: os.close(d)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)
args=['--webroot-base',str(base),'--transaction-id',name,'--release-id',name]
def call(stage,command):
    p=subprocess.run(command,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=50)
    note(stage,code=p.returncode)
    p.check_returncode()
def release(stage):
    extras=[]
    if stage=='check':
        r=json.loads(receipt.read_bytes())
        expected=r['trusted_input_identities']['PACKAGE_MANIFEST.json']
        paths=[]
        for bundle in Path('/var/lib/xj-cloud-release-intake').glob('pr122-first-five-*/bundle'):
            f=bundle/'PACKAGE_MANIFEST.json'
            if not f.is_file() or f.is_symlink(): continue
            a=f.stat()
            if (a.st_dev,a.st_ino)==(expected['device'],expected['inode']) and hashlib.sha256(f.read_bytes()).hexdigest()==r['package_manifest_sha256']: paths.append(bundle)
        if len(paths)!=1: raise RuntimeError('CHECK_BUNDLE_IDENTITY')
        extras=['--bundle',str(paths[0]),'--approved-package-manifest-sha256',r['package_manifest_sha256']]
    call(stage,['/usr/bin/python3','-B',str(publisher),stage]+args+extras)
def nginx(prefix):
    call(prefix+'nginx_test',['/usr/sbin/nginx','-t'])
    call(prefix+'nginx_reload',['/usr/bin/systemctl','reload','nginx'])
routes=[('/','index.html'),('/downloads/','downloads/index.html'),('/en/downloads/','en/downloads/index.html'),('/zh-cn/projects/geo-growth/','zh-cn/projects/geo-growth/index.html'),('/en/projects/geo-growth/','en/projects/geo-growth/index.html'),('/sitemap.xml','sitemap.xml'),('/marketplace/','marketplace/index.html')]
def web(root,routes,tries):
    passed=True
    for url,name in routes:
        expected=(root/'public'/name).read_bytes()
        match=False
        for i in range(tries):
            try:
                q=urllib.request.Request('https://xuanjunai.xin'+url,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Release-Check'})
                with urllib.request.urlopen(q,timeout=3) as response:
                    status=response.status; same=response.geturl()==q.full_url; match=same and response.read(2_000_001)==expected
            except urllib.error.HTTPError as e: status=e.code;same=False
            except OSError: status=0;same=False
            note('https',path=url,status=status,same_url=same,sha_match=match,attempt=i+1)
            if match: break
            if i+1<tries: time.sleep(1)
        passed=passed and match
    if not passed: raise RuntimeError('PUBLIC_MISMATCH')
try:
    set_conf(before,after)
    note('download_exact_installed')
    release('activate')
    nginx('')
    web(target,routes,2)
    release('check')
except Exception as e:
    note('failed',reason=type(e).__name__)
    try:
        if conf.read_bytes()==after:
            set_conf(after,before)
            note('download_exact_restored')
        if conf.read_bytes()!=before: raise RuntimeError('ROLLBACK_CONFIG')
        if (base/'current').resolve()==target:
            state=json.loads(receipt.read_bytes())['state']
            if state in {'ACTIVATION_INTENT','UNKNOWN_AFTER_ACTIVATE'}: release('reconcile')
            release('rollback')
            nginx('rollback_')
            web(prior,routes[:1],2)
        if (base/'current').resolve()!=prior: raise RuntimeError('ROLLBACK_POINTER')
        note('prior_active')
    except Exception as error:
        note('recovery_failed',reason=type(error).__name__)
        raise SystemExit(44)
    raise SystemExit(43)
note('checked')
PY
