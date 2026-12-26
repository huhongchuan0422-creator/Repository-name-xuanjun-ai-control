#!/bin/bash
set -eu
if ! pgrep -x 'dnf|yum|rpm|packagekitd|dnf-automatic' >/dev/null; then
 timeout 20 dnf -C clean all >/dev/null
fi
