#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,json,zipfile,subprocess,tempfile,os,grp,pwd,shutil,fcntl
root=Path('/var/lib/xj-cloud-release-intake')
package=Path('/srv/xj-shanghai-publish/registered-incoming/ops-ab7aea5aee440989a2a586a8a5927fa99950343fbc1171e705a6e8409683555d.zip')
model=root/'saas-office-xasr-fa5f63d6-model'
wheel=Path('/var/tmp/nhww-speech-authorized-stage.5QeYz35Y/python-aliyun-wheelhouse')
target=Path('/opt/xj-office-speech-ab7aea5a')
uid=pwd.getpwnam('xuanjun-customer').pw_uid
gid=pwd.getpwnam('xuanjun-customer').pw_gid
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
assert digest(package)=='ab7aea5aee440989a2a586a8a5927fa99950343fbc1171e705a6e8409683555d'
lock=(root/'saas-office-runtime.lock').open('ab')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
node=shutil.which('node')
assert node and subprocess.run([node,'-e','require("node:sqlite")'],capture_output=True).returncode==0
with zipfile.ZipFile(package) as z:
    names=json.loads(z.read('manifest.json'))
    assert set(z.namelist())==set(names)|{'manifest.json'}
    def check(proof):
        assert all((proof/k).resolve()==proof/k and digest(proof/k)==v for k,v in names.items())
        r=proof/'work/yhww-formal-recovery/ops-asr'
        pins=json.loads((r/'model-pins.json').read_bytes())
        assert len(pins)==4 and all(digest(r/'model'/k)==v for k,v in pins.items())
    if target.exists():
        check(target)
        raise SystemExit(0)
    if shutil.disk_usage(target.parent).free<450_000_000:raise SystemExit(141)
    with tempfile.TemporaryDirectory(dir=target.parent,prefix='.office-stage-') as tmp:
        path=Path(tmp)/'app'
        path.mkdir()
        for k,h in names.items():
            dest=path/k
            raw=z.read(k)
            assert dest.resolve().is_relative_to(path) and hashlib.sha256(raw).hexdigest()==h
            dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(raw)
        r=path/'work/yhww-formal-recovery/ops-asr'
        shutil.copytree(model,r/'model')
        proc=subprocess.run(['/usr/bin/python3','-m','pip','--disable-pip-version-check','install','-q','--no-index','--find-links',str(wheel),'--target',str(r/'python'),'numpy==2.4.6','sherpa-onnx==2.0.4','sherpa-onnx-core==2.0.4'],capture_output=True)
        if proc.returncode:raise SystemExit(142)
        check(path)
        for current,dirs,files in os.walk(path):
            os.chown(current,0,gid)
            os.chmod(current,0o750)
            for f in files:
                p=Path(current)/f
                assert p.resolve()==p
                os.chown(p,0,gid)
                os.chmod(p,0o640)
        os.rename(path,target)
        check(target)
        probe=target/'saas-1226/speech-integration/host/worker.mjs'
        result=subprocess.run(['/usr/sbin/runuser','-u','xuanjun-customer','--','/usr/bin/test','-r',str(probe)])
        if result.returncode:raise SystemExit(143)
PY
