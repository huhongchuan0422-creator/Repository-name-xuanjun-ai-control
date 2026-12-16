#!/usr/bin/bash
set -euo pipefail
egress=xj-v5-douyin-reference-egress.service
relay=xj-v5-douyin-reference-source.service
unit=/etc/systemd/system/$egress
guest=/opt/xj-v5-douyin-reference-v1/douyin-guest-inspector.cjs
backup=$(mktemp -d /var/backups/xj-v5-douyin-page.XXXXXXXX)
cp "$unit" "$backup/egress"
cp "$guest" "$backup/guest"
/usr/bin/python3 - "$unit" "$guest" <<'PY'
import os,subprocess,sys,tempfile
from pathlib import Path
unit,guest=map(Path,sys.argv[1:])
new=('lf-waf-js.byted-static.com','p-pc-weboff.byteimg.com')
def write(path,data):
 with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
  f.write(data.encode())
  os.fchmod(f.fileno(),0o644)
 os.replace(f.name,path)
text=unit.read_text()
lines=text.splitlines(keepends=True)
i=next(i for i,l in enumerate(lines) if l.startswith('ExecStart='))
assert '/opt/xj-v5-douyin-reference-v1/reference-source-egress.cjs 3436 ' in lines[i]
lines[i]=lines[i].rstrip() + ''.join(' '+host for host in new if host not in lines[i].split())+'\n'
s=guest.read_text()
anchor='const resourceDomains = ['
assert s.count(anchor)==1
if new[0] not in s:
 s=s.replace(anchor,anchor+"'lf-waf-js.byted-static.com', ")
subprocess.run(['/usr/bin/node-22','--check','-'],input=s.encode(),check=True)
write(unit,''.join(lines))
write(guest,s)
PY
if ! systemd-analyze verify "$unit" || ! systemctl daemon-reload || ! systemctl restart "$egress" "$relay"; then
 install -m 0644 "$backup/egress" "$unit"
 install -m 0644 "$backup/guest" "$guest"
 systemctl daemon-reload
 systemctl restart "$egress" "$relay"
 exit 157
fi
code=$(curl -sS --max-time 10 --noproxy '' --proxy http://127.0.0.1:3436 -o /dev/null -w '%{http_code}' \
  https://lf-waf-js.byted-static.com/obj/waf-jschallenge/out-sha256.js) || exit 158
[[ "$code" == 200 ]] || exit 159
