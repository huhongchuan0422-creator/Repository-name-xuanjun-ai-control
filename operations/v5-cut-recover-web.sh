#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
svc=xj-v5-a-cut-04.service
systemctl show "$svc" -p ActiveState -p MainPID -p MemoryCurrent -p TasksCurrent -p NRestarts -p ExecMainStatus
df -Pm / | tail -1
cat /proc/loadavg
probe(){
 curl --noproxy '*' --fail --silent --max-time 4 -o /dev/null -w 'local %{http_code} %{time_total}\n' http://127.0.0.1:18467/
}
if ! probe && ! probe; then
 echo CUT_LOCAL_UNRESPONSIVE
 p=$(systemctl show "$svc" -p MainPID --value)
 if [ "$p" -gt 1 ]; then
  ps -p "$p" -o pid,stat,pcpu,rss,nlwp,etime
  ps --ppid "$p" -o comm= | sort | uniq -c || true
  if ps --ppid "$p" -o comm= | grep -qx ffmpeg; then exit 41; fi
 fi
 systemctl restart "$svc"
 echo CUT_RESTARTED
 sleep 2
fi
probe || exit 42
for file in '' voice-ui-024689f3.js cut-workbench-1d80eced.js; do
 curl --noproxy '*' -fsS --resolve xuanjunai.xin:443:127.0.0.1 --max-time 6 -w 'site %{http_code} %{size_download} %{time_total}\n' -o /dev/null "https://xuanjunai.xin/video-studio/a-cut-04/$file" || exit 43
done
