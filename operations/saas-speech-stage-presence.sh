#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import file_digest
base=Path('/var/tmp/nhww-speech-authorized-stage.5QeYz35Y')
pins={'decoder.onnx':'a1cbc9eac2d5e3fb6617a218c67ad6daaa7f4e0fd225f08b2c22ab0413c8c257','encoder.int8.onnx':'908596dcc137a73b95be908ca55e88caa1b3dbbe8027c171615f4b0609c5eb1e','joiner.int8.onnx':'aedb7fa697b2ab43f20499826fff7c997eea7d67db77be97769aeeeb726e63b3','tokens.txt':'b818a60878b9aae978cbb8ad594acbd403d76d1af2e31ef4197c84e2dbdba27c'}
if not base.is_dir() or base.resolve()!=base: raise SystemExit(131)
if not (base/'python-aliyun-wheelhouse').is_dir(): raise SystemExit(132)
found=set()
for folder in [base,*[p for p in base.glob('model*') if p.is_dir() and not p.is_symlink()]]:
    for key,expected in pins.items():
        for p in [folder/key,*folder.glob('*/'+key)]:
            if p.is_file() and p.resolve()==p:
                with p.open('rb') as f:
                    if file_digest(f,'sha256').hexdigest()==expected:found.add(key)
if len(found)!=4:raise SystemExit(140+len(found))
PY
