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
"$py" -IB - "$sandbox" <<'PY'
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile
from json import loads
import sys
p=Path(sys.argv[1])
package=Path('/srv/xj-shanghai-publish/registered-incoming/ops-d5b69651745801c3895d93d4d3f1e821b7c4f0d7ca9604a42ad0c93c070071ac.zip')
assert sha256(package.read_bytes()).hexdigest()=='d5b69651745801c3895d93d4d3f1e821b7c4f0d7ca9604a42ad0c93c070071ac'
with ZipFile(package) as z:
    manifest=loads(z.read('manifest.json'))
    assert set(z.namelist())==set(manifest)|{'manifest.json'}
    for name,expected in manifest.items():
        target=p/name
        assert target.resolve().is_relative_to(p) and sha256(z.read(name)).hexdigest()==expected
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(z.read(name))
runtime=p/'work/yhww-formal-recovery/ops-asr'
(runtime/'model').symlink_to(p/'model')
(runtime/'python').symlink_to(p/'lib')
PY
chown -R xuanjun-customer "$sandbox"
NODE="$(command -v node)" || exit 138
/usr/sbin/runuser -u xuanjun-customer -- "$py" -IB - "$sandbox" "$NODE" <<'PY'
from pathlib import Path
import base64,json,subprocess,sys
p=Path(sys.argv[1])
node=sys.argv[2]
if subprocess.run([node,'-e','require("node:sqlite")'],capture_output=True).returncode:raise SystemExit(139)
worker=p/'saas-1226/speech-integration/host/worker.mjs'
def call(op,body,key=True,project='project-qa'):
    proc=subprocess.Popen([node,str(worker),'/usr/bin/python3',str(p/'isolated.sqlite')],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True,encoding='utf8')
    def send(data):print(json.dumps(data),file=proc.stdin,flush=True)
    send(dict(op=op,type='audio/wav' if op=='import' else 'application/json',bytes=base64.b64encode(body).decode()))
    for raw in proc.stdout:
        data=json.loads(raw)
        if 'check' in data:
            send(dict(tenantId='tenant-fixture',principalId='principal-fixture',projectId=project,appId='office-speech',revision=1,key=data['check']) if key else None)
        else:
            proc.stdin.close()
            assert proc.wait(timeout=20) in (0,1)
            return data
    raise SystemExit(149)
audio=(p/'voice.wav').read_bytes()
if call('import',audio,False)['code']!=403:raise SystemExit(150)
first=call('import',audio)
if first['code']!=200:raise SystemExit(151)
if first['result']['status']!='completed':raise SystemExit(152)
duplicate=call('import',audio)
if duplicate!=first:raise SystemExit(153)
key=json.dumps(dict(id=first['result']['id'])).encode()
result=call('transcript',key)
if result['code']!=200 or len(result['result']['text'])<35:raise SystemExit(154)
if call('transcript',key,project='other-qa')['code']==200:raise SystemExit(155)
if call('transcript',key,False)['code']!=403:raise SystemExit(156)
import sqlite3,time
db=sqlite3.connect(p/'isolated.sqlite',isolation_level=None)
task=first['result']['id']
db.execute("UPDATE speech_tasks SET status='queued',audio=?,transcript=NULL WHERE id=?",(audio,task))
lease=int(time.time()*1000)+60000
db.execute('UPDATE speech_delivery SET poll_after_ms=? WHERE task_id=?',(lease,task))
claim=call('import',audio)
if claim['code']!=200 or claim['result']!=dict(id=task,status='running'):raise SystemExit(162)
if db.execute('SELECT poll_after_ms FROM speech_delivery WHERE task_id=?',(task,)).fetchone()[0]!=lease:raise SystemExit(163)
db.execute('UPDATE speech_delivery SET poll_after_ms=1 WHERE task_id=?',(task,))
if call('import',audio)!=first:raise SystemExit(164)
if call('transcript',key)!=result:raise SystemExit(165)
status=db.execute('SELECT status,audio IS NULL FROM speech_tasks WHERE id=?',(task,)).fetchone()
if status!=('completed',1):raise SystemExit(166)
db.close()
PY
