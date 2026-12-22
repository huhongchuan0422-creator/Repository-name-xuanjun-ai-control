#!/usr/bin/bash
set -eu
cd /var/backups/xj-cold-sh-review-1222
if test ! -e restore.json && test -f copies.sqfs && ! pgrep -x mksquashfs >/dev/null && ! losetup -j "$PWD/copies.sqfs" | grep -q . && ! grep -q 'archived /' /run/xj-disk-sizes-1222; then
 for p in /root/official-site-{alias-review-kja2v3kd,brand-review-77kyff_b,domain-review-xejqjhb6,market-review-ppukwzvn}/candidate /var/lib/xj-cloud-release-intake/{pr122-first-five-x7bigg0u,pr122-geo-robots-d8a28b1a,pr122-orbit21-e0ea8925-r2-p9hh07_m};do test -d "$p";done
 rm -- copies.sqfs
fi
test "$(df -B1 --output=avail /|tail -1)" -gt 900000000