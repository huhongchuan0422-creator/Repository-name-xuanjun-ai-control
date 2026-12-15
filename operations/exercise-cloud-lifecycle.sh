#!/usr/bin/bash
set -euo pipefail
test "$(/usr/bin/id -u)" = 0
/usr/bin/python3 -IB - <<'PY'
import os, subprocess, tempfile, uuid
from pathlib import Path

def activate(base, version):
    next_link=base/"next"
    next_link.symlink_to("versions/"+version)
    os.replace(str(next_link),str(base/"active"))

def probe(base, marker):
    unit="xj-cloud-owner-test-"+uuid.uuid4().hex+".service"
    result=subprocess.run(
        ["/usr/bin/systemd-run","--quiet","--wait","--pipe","--collect","--unit="+unit,
         "-p","DynamicUser=yes","-p","NoNewPrivileges=yes","-p","PrivateNetwork=yes",
         "-p","ProtectSystem=strict","-p","TimeoutStartSec=5",
         "/usr/bin/python3","-IB",str(base/"active"/"service.py")],
        stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=8)
    return result.returncode==0 and result.stdout.strip()==marker

with tempfile.TemporaryDirectory(prefix="xj-owner-release-test-",dir="/run") as directory:
    root=Path(directory)
    root.chmod(0o755)
    (root/"versions").mkdir(mode=0o755)
    for version, payload in (("v1","print('v1')"),("v2","print('v2')"),("fault","raise SystemExit(17)")):
        path=root/"versions"/version
        path.mkdir(mode=0o755)
        application=path/"service.py"
        application.write_text(payload+"\n",encoding="ascii")
        application.chmod(0o644)
    for version, marker in (("v1",b"v1"),("v2",b"v2")):
        activate(root,version)
        if not probe(root,marker):
            raise SystemExit("install or upgrade not healthy")
    activate(root,"fault")
    if probe(root,b"fault"):
        raise SystemExit("faulty release was accepted")
    activate(root,"v2")
    if not probe(root,b"v2"):
        raise SystemExit("failure recovery not healthy")
    activate(root,"v1")
    if not probe(root,b"v1"):
        raise SystemExit("rollback not healthy")
PY
