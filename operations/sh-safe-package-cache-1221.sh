#!/usr/bin/bash
set -euo pipefail
before=$(df -B1 --output=avail / | tail -1 | tr -d ' ')
cache=$(du -sb /var/cache/apt/archives 2>/dev/null | cut -f1 || true)
status=unused_or_empty
if [ "${cache:-0}" -gt 1048576 ]; then
  if pgrep -x 'apt|apt-get|aptitude|dpkg|unattended-upgr' >/dev/null; then
    status=active_package_job
  elif /usr/bin/timeout 45 /usr/bin/apt-get clean; then
    status=apt_download_cache_cleaned
  else
    status=package_cache_busy_or_error
  fi
fi
after=$(df -B1 --output=avail / | tail -1 | tr -d ' ')
printf '{"before":%s,"after":%s,"free_delta":%s,"apt_cache_before":%s,"result":"%s"}\n' "$before" "$after" "$((after-before))" "${cache:-0}" "$status"
