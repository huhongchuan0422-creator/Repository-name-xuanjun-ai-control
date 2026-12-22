#!/usr/bin/bash
set -eu
cd /var/backups/xj-cold-sh-review-1222
if ! test -s restore.json && test -f copies.sqfs; then
 for pid in $(pgrep -x mksquashfs || true); do
 if tr '\0' '\n' < /proc/$pid/cmdline|grep -Fxq "$PWD/copies.sqfs"; then kill -TERM "$pid"; fi
 done
 sleep 2
 if test ! -s restore.json && ! grep -q 'archived /' /run/xj-disk-sizes-1222 && test -f copies.sqfs; then
 rm -- copies.sqfs
 fi
fi
test "$(df -B1 --output=avail /|tail -1)" -gt 750000000