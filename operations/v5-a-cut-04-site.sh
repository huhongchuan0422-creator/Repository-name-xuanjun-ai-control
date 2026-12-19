#!/usr/bin/bash
set -euo pipefail
umask 022
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9 || exit 10
digest=21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf
src=/srv/xj-shanghai-publish/registered-incoming/ops-$digest.zip
name=xj-v5-a-cut-04
app=/opt/$name-$digest
unit=/etc/systemd/system/$name.service
conf=/etc/nginx/conf.d/pr122-xuanjunai-https.conf
test -f "$src" && test ! -L "$src" || exit 11
test ! -e "$app" && test ! -e "$unit" || exit 12
test "$(grep -Fc 'location ^~ /video-studio/ {' "$conf")" = 1 || exit 13
if grep -Fq /video-studio/a-cut-04 "$conf"; then exit 14; fi
test -x /opt/xj-video-tools/ffmpeg-8.1/bin/ffmpeg || exit 15
backup=$(mktemp -d /var/backups/v5-a-cut-04.XXXXXXXX)
cp -a "$conf" "$backup/before.conf"
cp "$src" "$backup/kit.zip"
echo "$digest  $backup/kit.zip" | sha256sum -c - || exit 16
mkdir "$app"
changed=0
rollback(){
 code=$?
 if [ "$changed" = 1 ] && cmp -s "$conf" "$backup/after.conf"; then
   cp -a "$backup/before.conf" "$conf"
   nginx -t && systemctl reload nginx
 fi
 systemctl disable --now "$name" || true
 if [ -f "$unit" ]; then mv "$unit" "$backup/failed.service"; fi
 mv "$app" "$backup/failed"
 systemctl daemon-reload
 exit "$code"
}
trap rollback EXIT
python3 - "$backup/kit.zip" "$app" <<'PY' || exit 17
from pathlib import Path
from zipfile import ZipFile
import sys
with ZipFile(sys.argv[1]) as z:
 for f in z.infolist():
  p=Path(f.filename)
  assert not p.is_absolute() and '..' not in p.parts
  if f.is_dir(): continue
  assert p.suffix in ('.cjs','.js','.css','.mjs','.html','.svg')
  target=Path(sys.argv[2])/p
  target.parent.mkdir(parents=True,exist_ok=True)
  target.write_bytes(z.read(f))
PY
cat > "$unit" <<EOF
[Unit]
Description=V5 A cut preview
After=network.target
[Service]
DynamicUser=yes
WorkingDirectory=$app
Environment=V5_A_PORT=18467
Environment=PLAYWRIGHT_BROWSERS_PATH=/opt/xj-v5-douyin-browser-1.66.0/browsers
Environment=HOME=/tmp
ExecStart=/usr/bin/node-22 $app/serve-preview.cjs
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectControlGroups=yes
ProtectKernelModules=yes
RestrictSUIDSGID=yes
CapabilityBoundingSet=
MemoryMax=1100M
CPUQuota=175%
TasksMax=350
TimeoutStopSec=8
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl start "$name" || exit 18
for i in {1..20}; do
 if curl -fsS --max-time 2 http://127.0.0.1:18467/ -o local.html; then break; fi
 sleep .3
done
cmp local.html "$app/preview/index.html" || exit 19
systemctl is-active --quiet "$name" || exit 20
python3 - "$conf" "$backup" <<'PY' || exit 21
from pathlib import Path
import sys,shutil
p=Path(sys.argv[1])
b=Path(sys.argv[2])
marker='    location ^~ /video-studio/ {'
data=(b/'before.conf').read_bytes()
block=b'''    location ^~ /video-studio/a-cut-04/ {
        access_log off;
        client_max_body_size 160m;
        proxy_pass http://127.0.0.1:18467/;
        proxy_set_header Host 127.0.0.1:18467;
        proxy_set_header Cookie "";
        proxy_set_header Authorization "";
        proxy_http_version 1.1;
        proxy_read_timeout 300s;
        proxy_send_timeout 180s;
        proxy_request_buffering on;
        proxy_buffering off;
        proxy_hide_header Set-Cookie;
    }
'''
assert data.count(marker.encode())==1 and p.read_bytes()==data
new=b/'after.conf'
new.write_bytes(data.replace(marker.encode(),block+marker.encode()))
tmp=p.with_suffix('.a04tmp')
shutil.copy2(p,tmp)
tmp.write_bytes(new.read_bytes())
tmp.replace(p)
PY
changed=1
nginx -t || exit 22
systemctl reload nginx || exit 23
url=https://xuanjunai.xin/video-studio/a-cut-04/
for i in {1..20}; do
 curl --resolve xuanjunai.xin:443:127.0.0.1 -fsS --max-time 2 "$url" -o online.html && cmp -s online.html local.html && break
 sleep .3
done
cmp online.html local.html || exit 24
curl --resolve xuanjunai.xin:443:127.0.0.1 -fsS --max-time 3 "${url}cut-workbench.js" -o check.js || exit 25
cmp check.js "$app/preview/cut-workbench.js" || exit 26
systemctl enable "$name" || exit 27
ln -s "$backup" "$app.rollback"
trap - EXIT

