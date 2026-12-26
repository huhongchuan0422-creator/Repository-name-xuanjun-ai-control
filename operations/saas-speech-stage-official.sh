#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib, tempfile, shutil, tarfile, os, fcntl
from urllib.request import urlopen
url="https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-x-asr-480ms-streaming-zipformer-transducer-zh-en-punct-int8-2026-06-05.tar.bz2"
expected="fa5f63d618e5a01526e275a358bb7772e403f84808a4769fba52cffd8160bf74"
pins={"decoder.onnx":"a1cbc9eac2d5e3fb6617a218c67ad6daaa7f4e0fd225f08b2c22ab0413c8c257","encoder.int8.onnx":"908596dcc137a73b95be908ca55e88caa1b3dbbe8027c171615f4b0609c5eb1e","tokens.txt":"b818a60878b9aae978cbb8ad594acbd403d76d1af2e31ef4197c84e2dbdba27c","joiner.int8.onnx":"aedb7fa697b2ab43f20499826fff7c997eea7d67db77be97769aeeeb726e63b3"}
base=Path('/var/lib/xj-cloud-release-intake')
assert base.resolve()==base and base.is_dir()
dest=base/'saas-office-xasr-fa5f63d6-model'
def verified(path):
    return path.resolve()==path and all((path/n).resolve()==path/n and (path/n).is_file() and digest(path/n)==h for n,h in pins.items())
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
with (base/'saas-office-xasr-stage.lock').open('ab') as lock:
    fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    if dest.exists():
        if not verified(dest):raise SystemExit(141)
        raise SystemExit(0)
    if shutil.disk_usage(base).free<400_000_000:raise SystemExit(142)
    with tempfile.TemporaryDirectory(dir=base,prefix='.saas-asr-') as working:
        root=Path(working)
        archive=root/'upstream.tar.bz2'
        model=root/'model'
        model.mkdir(mode=0o700)
        try:
            count=0
            with urlopen(url,timeout=25) as stream, archive.open('xb') as output:
                while chunk:=stream.read(1024*1024):
                    count+=len(chunk)
                    if count>133895136:raise SystemExit(143)
                    output.write(chunk)
        except (OSError,ValueError):raise SystemExit(144)
        if count!=133895136 or digest(archive)!=expected:raise SystemExit(143)
        with tarfile.open(archive,mode='r|bz2') as tar:
            for entry in tar:
                key=entry.name.rsplit('/',1)[-1]
                if entry.isfile() and key in pins:
                    with tar.extractfile(entry) as stream, (model/key).open('xb') as output:
                        shutil.copyfileobj(stream,output)
        if not verified(model):raise SystemExit(145)
        os.rename(model,dest)
        assert verified(dest)
PY
