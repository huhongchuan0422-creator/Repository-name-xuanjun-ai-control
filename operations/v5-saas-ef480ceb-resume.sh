#!/bin/bash
set -Eeuo pipefail
trap 'exit $((50+LINENO))' ERR
umask 077
exec 9>/run/xj-v5-saas-install.lock
flock -n 9
svc=xj-v5-saas-video.service
unit=/etc/systemd/system/$svc
conf=/etc/nginx/conf.d/pr122-xuanjunai-https.conf
app='/opt/xj-v5-saas-ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374'
if grep -q '/customer/workspace/saas-video/' "$conf" || test -e "$unit";then echo EXISTING_VIDEO_SAAS;exit 41;fi
test -x /usr/bin/node-22
test -x /opt/xj-video-tools/ffmpeg-8.1/bin/ffmpeg
test -x /opt/xj-video-tools/ffmpeg-8.1/bin/ffprobe
if ss -ltnH 'sport = :18199' | grep -q .;then exit 42;fi
backup=$(mktemp -d /var/backups/v5-saas-video.XXXXXXXX)
cp -p "$conf" "$backup/before.conf"
cat /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p0 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p1 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p2 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p3 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p4 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p5 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p6 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p7 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p8 /var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p9 > "$backup/payload"
echo 'ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374  '"$backup/payload" | sha256sum -c -
python3 - "$backup" "$app" <<'PY'
import base64,json,zlib,sys
from pathlib import Path
b,app=map(Path,sys.argv[1:])
app.mkdir(mode=0o755,exist_ok=True)
for name,data in json.loads(zlib.decompress((b/'payload').read_bytes())).items():
 p=app/name
 p.parent.mkdir(mode=0o755,exist_ok=True)
 p.parent.chmod(0o755)
 p.write_bytes(base64.b64decode(data));p.chmod(0o644)
s=(b/'before.conf').read_bytes()
anchor=b'location ^~ /video-studio/a-cut-04/ {'
assert s.count(anchor)==1
(b/'after.conf').write_bytes(s.replace(anchor,"location ~ ^/customer/workspace/saas-video/(?<video_action>cut-(?:detect|render|part|status|result|release))$ {\n    if ($request_method != POST) { return 403; }\n    if ($http_origin != \"https://xuanjunai.xin\") { return 403; }\n    proxy_pass http://127.0.0.1:18199/$video_action$is_args$args;\n    proxy_http_version 1.1;\n    proxy_set_header Host 127.0.0.1:18199;\n    proxy_set_header Origin http://127.0.0.1:18199;\n    proxy_set_header Cookie $http_cookie;\n    proxy_set_header X-CSRF-Token $http_x_csrf_token;\n    proxy_set_header X-Desktop-Account $http_x_desktop_account;\n    proxy_set_header X-Video-Project $http_x_video_project;\n    proxy_set_header X-Video-Revision $http_x_video_revision;\n    proxy_pass_request_headers on;\n    proxy_cache off;\n}\n".encode()+b'\n    '+anchor))
PY
/usr/bin/node-22 --check "$app/serve.cjs"
site=https://xuanjunai.xin
probe(){ curl --max-time 12 --resolve xuanjunai.xin:443:127.0.0.1 -sS -o /dev/null -w '%{http_code}' "$@"; }
for route in /video-studio/a-cut-04/ /customer/center/;do test "$(probe "$site$route")" = 200;done
rollback(){ code=$?;trap - EXIT;if cmp -s "$conf" "$backup/after.conf";then cp -p "$backup/before.conf" "$conf";nginx -t && systemctl reload nginx;fi;systemctl disable --now "$svc" || true;rm -f "$unit";systemctl daemon-reload;exit "$code"; }
trap rollback EXIT
cat > "$unit" <<UNIT
[Unit]
Description=Video SaaS isolated processing
After=network.target
[Service]
DynamicUser=yes
WorkingDirectory=$app
Environment=V5_A_PORT=18199
ExecStart=/usr/bin/node-22 $app/serve.cjs
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
PrivateDevices=yes
Restart=on-failure
[Install]
WantedBy=multi-user.target
UNIT
chmod 644 "$unit"
systemctl daemon-reload
systemctl enable --now "$svc"
sleep 1
test "$(curl -sS --max-time 6 -o /dev/null -w '%{http_code}' -X POST -H 'Origin: http://127.0.0.1:18199' -H 'X-Cut-Probe: 1' http://127.0.0.1:18199/cut-status)" = 403
cmp "$conf" "$backup/before.conf"
cat "$backup/after.conf" > "$conf"
nginx -t
systemctl reload nginx
sleep 2
for route in cut-detect cut-render cut-part cut-status cut-result cut-release;do
 test "$(probe -X POST -d x -H "Origin: $site" "$site/customer/workspace/saas-video/$route")" = 403
done
test "$(probe -X POST -H "Origin: $site" -H 'X-Cut-Probe: 1' "$site/customer/workspace/saas-video/cut-status")" = 403
for route in /video-studio/a-cut-04/ /customer/center/;do test "$(probe "$site$route")" = 200;done
trap - EXIT
echo "VIDEO_SAAS_INSTALLED backup=$backup"
