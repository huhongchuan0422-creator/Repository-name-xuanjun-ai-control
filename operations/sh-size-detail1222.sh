#!/usr/bin/bash
set -eu
t=$(mktemp /run/xjd.XXXXXXXX)
trap 'rm -f "$t"' EXIT
{
cd /var/www/wenwenwenyiyiyi.work
readlink -f current
ls -lt releases|head -14
ls -ld releases/pr122-website-domain-20261212-01/*|head
find releases -type f -printf '%u %m %n\n'|sort|uniq -c|sort -rn|head
find releases -type f -printf '%s %p\n'|sort -rn|head -4
du -sm /home/githubrunner/actions-runner/_work/_update/*
ls -ld /home/githubrunner/actions-runner/{externals,bin}
command -v unsquashfs || true
ls -ld /root/official-site-*-review-*/candidate /var/lib/xj-cloud-release-intake/pr122-*-????????
} > "$t" 2>&1 || true
install -m 600 -o xj-shanghai-publish "$t" /run/xj-disk-sizes-1222