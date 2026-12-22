#!/usr/bin/bash
set -eu
cd /var/backups/xj-cold-sh-review-1222
test ! -s restore.json
test -f copies.sqfs