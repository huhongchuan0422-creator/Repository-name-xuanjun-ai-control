#!/usr/bin/bash
set -euo pipefail
root=/opt/xj-v5-douyin-reference-v1
relay=xj-v5-douyin-reference-source.service
egress=xj-v5-douyin-reference-egress.service
units=/etc/systemd/system
backup=$(mktemp -d /var/backups/v5-douyin-embed-adapter.XXXXXXXX)
cp "$root/douyin-guest-inspector.cjs" "$backup/guest.cjs"
cp "$units/$relay" "$backup/$relay"
cp "$units/$egress" "$backup/$egress"
/usr/bin/python3 - "$root" "$units/$relay" "$units/$egress" <<'PY'
import os,base64,zlib,sys,subprocess,re,tempfile
from pathlib import Path
root,service,egress=map(Path,sys.argv[1:])
def write(path,data):
 with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
  f.write(data)
  os.fchmod(f.fileno(),0o644)
 os.replace(f.name,path)
data=zlib.decompress(base64.b64decode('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'))
subprocess.run(['/usr/bin/node-22','--check','-'],input=data,check=True)
browser=(root/'headless-shell.path').read_text().strip()
assert browser.startswith('/opt/xj-v5-douyin-browser-1.66.0/browsers/') and os.access(browser,os.X_OK)
unit,count=re.subn(r'^Environment=V5_DOUYIN_BROWSER=.*$','Environment=V5_DOUYIN_BROWSER='+browser,service.read_text(),flags=re.M)
assert count==1
lines=egress.read_text().splitlines()
n=next(i for i,l in enumerate(lines) if l.startswith('ExecStart='))
assert '/opt/xj-v5-douyin-reference-v1/reference-source-egress.cjs 3436 ' in lines[n]
for host in ('open.douyin.com','lf-developer-cdn.open-douyin.com','mssdk.bytedance.com'):
 if host not in lines[n].split():lines[n]+=' '+host
write(root/'douyin-guest-inspector.cjs',data)
write(service,unit.encode())
write(egress,('\n'.join(lines)+'\n').encode())
PY
if ! systemd-analyze verify "$units/$relay" "$units/$egress" || ! systemctl daemon-reload ||
   ! systemctl restart "$egress" "$relay"; then
 install -m 0644 "$backup/guest.cjs" "$root/douyin-guest-inspector.cjs"
 install -m 0644 "$backup/$relay" "$backup/$egress" "$units/"
 systemctl daemon-reload
 systemctl restart "$egress" "$relay"
 exit 202
fi
