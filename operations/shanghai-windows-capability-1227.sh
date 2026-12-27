#!/bin/bash
set -eu
v=0
if [ "$(uname -s)" = Linux ]; then v=$((v+1)); fi
if command -v virsh >/dev/null && virsh list --all --name | grep -Eiq 'win(dows|10|11|2[0-9])'; then v=$((v+2)); fi
if [ -c /dev/kvm ]; then v=$((v+4)); fi
if command -v docker >/dev/null && docker ps --format '{{.Image}}' | grep -Eiq 'dockurr/windows|windowsserver'; then v=$((v+8)); fi
if systemctl is-active --quiet xuanjun-customer-center.service; then v=$((v+16)); fi
exit $((90+v))