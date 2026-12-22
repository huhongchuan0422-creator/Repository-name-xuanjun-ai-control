#!/usr/bin/bash
set -euo pipefail
id xj-shanghai-publish >/dev/null
cd /etc/systemd/system
test ! -e xj-disk-care.socket
test ! -e xj-disk-care@.service
test ! -e /usr/local/sbin/xj-disk-care
umask 022
cat > /usr/local/sbin/xj-disk-care <<'SCRIPT'
#!/usr/bin/bash
set -eu
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
exec 9>/run/xj-disk-care.lock
flock -n 9 || exit 1
before=$(df -B1 --output=avail /|tail -1)
status=idle
if pgrep -x 'rpm|dnf|yum|packagekitd|apt|apt-get|dpkg|unattended-upgr' >/dev/null; then
 status=busy
elif test -x /usr/bin/dnf; then
 timeout 90 /usr/bin/dnf -C clean packages >&2
 status=dnf
elif test -x /usr/bin/apt-get; then
 timeout 90 /usr/bin/apt-get clean >&2
 status=apt
fi
after=$(df -B1 --output=avail /|tail -1)
echo "done $status $((before)) $((after))"
SCRIPT
chmod 0755 /usr/local/sbin/xj-disk-care
cat > xj-disk-care.socket <<'UNIT'
[Socket]
ListenStream=/run/xj-disk-care.sock
SocketUser=xj-shanghai-publish
SocketMode=0600
Accept=yes
MaxConnections=1
[Install]
WantedBy=sockets.target
UNIT
cat > xj-disk-care@.service <<'UNIT'
[Service]
ExecStart=/usr/local/sbin/xj-disk-care
StandardInput=socket
StandardOutput=socket
StandardError=journal
NoNewPrivileges=yes
ProtectHome=yes
PrivateTmp=yes
ProtectSystem=full
RuntimeMaxSec=125
UNIT
systemctl daemon-reload
systemctl enable --now xj-disk-care.socket
systemctl is-active --quiet xj-disk-care.socket