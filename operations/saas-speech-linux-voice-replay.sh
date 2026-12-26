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
"$py" -IB - "$sandbox" <<'PY'
from pathlib import Path
import sys, zipfile, hashlib
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-f1193522e4a2e1e485aab755cdf8438d9ffbf1147c1b4576cb47ff1eab41b2d3.zip')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='f1193522e4a2e1e485aab755cdf8438d9ffbf1147c1b4576cb47ff1eab41b2d3'
with zipfile.ZipFile(p) as z:
    assert z.namelist()==['04-seven-action-points.wav']
    b=z.read(z.namelist()[0])
assert hashlib.sha256(b).hexdigest()=='546712b92e14a93800541469ddab5df10bc50e130482bcb8d802e2dfa20e0e2a'
(Path(sys.argv[1])/'voice.wav').write_bytes(b)
PY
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
import wave,traceback
def diagnostic(t,e,tb):sys.exit(70+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=diagnostic
with wave.open(str(p/'voice.wav')) as wav:
    assert (wav.getnchannels(),wav.getsampwidth(),wav.getframerate())==(1,2,16000)
    frames=np.frombuffer(wav.readframes(wav.getnframes()),dtype='<i2').astype(np.float32)/32768
for offset in range(0,len(frames),7680):
    stream.accept_waveform(16000,frames[offset:offset+7680])
    while r.is_ready(stream):r.decode_stream(stream)
stream.accept_waveform(16000,np.zeros(30720,dtype=np.float32))
stream.input_finished()
while r.is_ready(stream):r.decode_stream(stream)
result=r.get_result(stream)
if len(result.strip())<35:raise SystemExit(151)
import hashlib
if hashlib.sha256(result.encode()).hexdigest()!='e1a769d9290d2c1914817084633d81587e3012150bbec5a4849128b501e989e9':raise SystemExit(153)
PY
