#!/usr/bin/bash
set -euo pipefail
exec /usr/bin/python3 -IB - <<'CHECK'
import hashlib, io, os, re, stat, subprocess, tempfile, uuid, zipfile
from pathlib import Path
archive=Path("/var/lib/xj-cloud-release-intake/verified/5764c88e066a194585f660884e05655130bc7ce5e8a08f77c35167c7325f1bd4.zip")
info=archive.lstat()
if not stat.S_ISREG(info.st_mode) or info.st_uid!=0 or stat.S_IMODE(info.st_mode)!=0o600 or info.st_size>65536:raise SystemExit(10)
data=archive.read_bytes()
if hashlib.sha256(data).hexdigest()!="5764c88e066a194585f660884e05655130bc7ce5e8a08f77c35167c7325f1bd4":raise SystemExit(11)
with zipfile.ZipFile(io.BytesIO(data)) as package:
    names=("check-shanghai-unix.cjs","generic-api-unix-relay.cjs","generic-editing-fd.cjs")
    if sorted(package.namelist())!=sorted(names):raise SystemExit(12)
    kit={name:package.read(name).decode("utf-8") for name in names}
source=Path("/home/admin/v5/private-renderer")
pins={"dist/render-effects-contract.js":"bb67816ff15e92c142022f7ef8049e8bddf7adf68cd2f6c7eb4122277031e233","dist/render-contract.js":"22b6e688e918140706797e779df7b173501397a89b7b6170556d3b6026e43652","local-render/render-effects.cjs":"ecade1b4677b23131a034b0631a56474e99e413dcd8d11192a8e4cc701248992"}
extras=["render.cjs","recovered-v5-action-motion.cjs","recovered-v5-composition.cjs","recovered-v5-marker-edits.cjs","recovered-v5-native-transitions.cjs","recovered-v5-sound-rhythm.cjs"]
def sha(data):return hashlib.sha256(data).hexdigest()
def read(p):
    i=p.lstat()
    if p.resolve()!=p or not stat.S_ISREG(i.st_mode) or i.st_mode&0o022 or i.st_size>1048576:
        raise SystemExit(3)
    return p.read_bytes()
unit="xj-video-settings.service"
def pid():
    return subprocess.check_output(["/usr/bin/systemctl","show",unit,"-p","MainPID","--value"],timeout=5)
before=pid()
if not before.strip().isdigit() or int(before)<2:raise SystemExit(4)
bin=Path("/opt/xj-video-tools/ffmpeg-8.1/bin")
with tempfile.TemporaryDirectory(prefix="xj-v5-unix-code-",dir="/run") as tmp:
    root=Path(tmp)
    root.chmod(0o755)
    for folder in ("dist","local-render"):
        (root/folder).mkdir(mode=0o755)
        (root/folder).chmod(0o755)
    for name in [*pins,*("local-render/"+n for n in extras)]:
        data=read(source/name)
        if name in pins and sha(data)!=pins[name]:raise SystemExit(5)
        (root/name).write_bytes(data)
        (root/name).chmod(0o644)
    live=Path("/opt/xj-video-settings/video-render-parts-611b666d/reference-render.cjs")
    data=read(live)
    if sha(data)!="611b666d2df228f036f4a586f4b9bc034563e811feb4ae74a31794309270e957":raise SystemExit(6)
    (root/"reference-render.cjs").write_bytes(data)
    (root/"reference-render.cjs").chmod(0o644)
    for name,contents in kit.items():
        if not re.fullmatch("[a-z-]+\\.cjs",name):raise SystemExit(7)
        (root/name).write_text(contents,encoding="utf-8")
        (root/name).chmod(0o644)
    state="xj-v5-unix-check-"+uuid.uuid4().hex[:12]
    cmd=["/usr/bin/systemd-run","--quiet","--wait","--pipe","--collect","--unit="+state,
         "-p","DynamicUser=yes","-p","ProtectHome=yes","-p","ProtectSystem=strict","-p","PrivateNetwork=yes",
         "-p","NoNewPrivileges=yes","-p","RuntimeDirectory="+state,"-p","RuntimeDirectoryMode=0700",
         "-p","TimeoutStartSec=30","--setenv=PATH="+str(bin)+":/usr/bin",
         "--setenv=FONTCONFIG_FILE=/opt/xj-v5-render-fontconfig/fonts.conf","/usr/bin/node-22",
         str(root/"check-shanghai-unix.cjs"),"/run/"+state,str(root/"local-render/render-effects.cjs"),
         str(bin/"ffmpeg"),str(bin/"ffprobe")]
    result=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=40)
    if result.returncode or b"SHANGHAI_V5_UNIX_JOB_RECEIPT_PASS" not in result.stdout:
        raise SystemExit(8)
if pid()!=before:raise SystemExit(9)
CHECK
