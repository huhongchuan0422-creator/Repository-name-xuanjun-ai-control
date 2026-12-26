#!/usr/bin/env bash
set -euo pipefail
umask 077
py=/usr/bin/python3
wheels=/var/tmp/nhww-speech-authorized-stage.5QeYz35Y/python-aliyun-wheelhouse
model=/var/lib/xj-cloud-release-intake/saas-office-xasr-fa5f63d6-model
test -d "$wheels" && test -d "$model"
sandbox="$(mktemp -d /var/tmp/saas-office-linux.XXXXXXXX)"
cleanup(){ /usr/bin/python3 -I -c 'import sys, shutil; from pathlib import Path; p=Path(sys.argv[1]); assert p.parent==Path("/var/tmp") and p.name.startswith("saas-office-linux.") and p.resolve()==p; shutil.rmtree(p)' "$sandbox"; }
trap cleanup EXIT
"$py" -m pip --disable-pip-version-check install -q --no-index --find-links "$wheels" --target "$sandbox/lib" numpy==2.4.6 sherpa-onnx==2.0.4 sherpa-onnx-core==2.0.4 || exit 131
install -m 0700 -d "$sandbox/model"
for name in decoder.onnx encoder.int8.onnx joiner.int8.onnx tokens.txt;do install -m 0400 "$model/$name" "$sandbox/model/$name";done
chown -R xuanjun-customer "$sandbox"
/usr/sbin/runuser -u xuanjun-customer -- "$py" -IB - "$sandbox" <<'PY'
import sys,pwd,os
from pathlib import Path
p=Path(sys.argv[1])
assert os.getuid()==pwd.getpwnam('xuanjun-customer').pw_uid
sys.path.insert(0,str(p/'lib'))
import numpy as np
import sherpa_onnx
m=p/'model'
r=sherpa_onnx.OnlineRecognizer.from_transducer(tokens=str(m/'tokens.txt'),encoder=str(m/'encoder.int8.onnx'),decoder=str(m/'decoder.onnx'),joiner=str(m/'joiner.int8.onnx'),sample_rate=16000,feature_dim=80,num_threads=1,provider='cpu')
stream=r.create_stream()
stream.accept_waveform(16000,np.zeros(32000,dtype=np.float32))
stream.input_finished()
rounds=0
while r.is_ready(stream):
    r.decode_stream(stream)
    rounds+=1
assert rounds>0 and not r.get_result(stream).strip()
PY
