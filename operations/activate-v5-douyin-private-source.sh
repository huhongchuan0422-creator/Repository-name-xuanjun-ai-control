#!/usr/bin/bash
set -euo pipefail
root=/opt/xj-v5-douyin-reference-v1
runtime=/opt/xj-v5-douyin-browser-1.66.0
export PLAYWRIGHT_BROWSERS_PATH="$runtime/browsers"
browser=$(/usr/bin/node-22 -e 'process.stdout.write(require(process.argv[1]).chromium.executablePath())' "$runtime/playwright-core")
[[ -x "$browser" ]] || exit 61
for f in douyin-guest-inspector douyin-reference-source kuaishou-reference-source kuaishou-reference-socket kuaishou-reference-source-fd reference-source-egress; do
 /usr/bin/node-22 --check "$root/$f.cjs" || exit 62
done
port=3436
base=xj-v5-douyin-reference
units=/etc/systemd/system
for name in "$base-egress.service" "$base-source.service" "$base-source.socket"; do
 [[ ! -e "$units/$name" ]] || exit 63
done
if ss -lnt "( sport = :$port )" | grep -q "127.0.0.1:$port"; then exit 64; fi
staged=$(mktemp -d)
trap 'rm -f "$staged"/*.service "$staged"/*.socket "$staged"/probe; rmdir "$staged"' EXIT
cat > "$staged/$base-egress.service" <<EOF
[Unit]
Description=V5 Douyin reference HTTPS egress
After=network-online.target
[Service]
Type=exec
DynamicUser=yes
ExecStart=/usr/bin/node-22 $root/reference-source-egress.cjs $port v.douyin.com www.douyin.com www.iesdouyin.com lf-c-flwb.bytetos.com lf-douyin-pc-web.douyinstatic.com lf-security.bytegoofy.com live.douyin.com sf1-cdn-tos.douyinstatic.com v3-dy-o.zjcdn.com v5-dy-ov-experiment.zjcdn.com
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
[Install]
WantedBy=multi-user.target
EOF
cat > "$staged/$base-source.service" <<EOF
[Unit]
Description=V5 Douyin private reference source
Requires=$base-source.socket $base-egress.service
After=$base-egress.service
[Service]
Type=exec
DynamicUser=yes
ExecStart=/usr/bin/node-22 --use-env-proxy $root/kuaishou-reference-source-fd.cjs douyin
Environment=NODE_PATH=$runtime
Environment=V5_DOUYIN_BROWSER=$browser
Environment=HTTPS_PROXY=http://127.0.0.1:$port
Environment=V5_DOUYIN_APPROVED_PROXY=http://127.0.0.1:$port
UnsetEnvironment=HTTP_PROXY http_proxy https_proxy ALL_PROXY all_proxy NO_PROXY no_proxy NODE_OPTIONS NODE_TLS_REJECT_UNAUTHORIZED
IPAddressDeny=any
IPAddressAllow=localhost
RestrictAddressFamilies=AF_UNIX AF_INET AF_NETLINK
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
UMask=0077
EOF
cat > "$staged/$base-source.socket" <<EOF
[Unit]
Description=V5 Douyin reference Unix socket
[Socket]
ListenStream=/run/$base-source.sock
SocketUser=root
SocketGroup=xj-video-settings
SocketMode=0660
FileDescriptorName=v5-douyin-reference-source
RemoveOnStop=yes
[Install]
WantedBy=sockets.target
EOF
systemd-analyze verify "$staged"/*.service "$staged"/*.socket || exit 65
install -m 0644 "$staged"/*.service "$staged"/*.socket "$units/"
systemctl daemon-reload
systemctl start "$base-source.socket" "$base-egress.service" || exit 66
code=$(curl -sS --max-time 65 --unix-socket "/run/$base-source.sock" -H 'Content-Type: application/json' \
 --data '{"url":"https://www.douyin.com/video/7355643569257991461"}' -o "$staged/probe" -w '%{http_code}' \
 http://localhost/reference-source/douyin) || exit 67
[[ "$code" == 200 ]] || {
 grep -q REFERENCE_SOURCE_MEDIA_INVALID "$staged/probe" && exit 68
 grep -q REFERENCE_SOURCE_DOWNLOAD_DISABLED "$staged/probe" && exit 69
 exit 70
}
[[ $(wc -c < "$staged/probe") -gt 50000 ]] || exit 71
[[ $(dd if="$staged/probe" bs=1 count=4 skip=4 status=none) == ftyp ]] || exit 72
systemctl enable "$base-source.socket" "$base-egress.service" || exit 73
