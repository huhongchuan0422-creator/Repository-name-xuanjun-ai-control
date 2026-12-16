#!/usr/bin/bash
set -euo pipefail
service=xj-v5-douyin-reference-source.service
pid=$(systemctl show "$service" -p MainPID --value)
[[ "$pid" -gt 1 ]] || exit 170
cgroup=$(systemctl show "$service" -p ControlGroup --value)
[[ "$cgroup" == /system.slice/xj-v5-douyin-reference-source.service ]] || exit 171
root=/sys/fs/cgroup$cgroup
if [[ -r "$root/memory.events" ]] && awk '$1=="oom_kill" && $2>0{hit=1} END{exit !hit}' "$root/memory.events"; then exit 172; fi
if [[ -r "$root/pids.events" ]] && awk '$1=="max" && $2>0{hit=1} END{exit !hit}' "$root/pids.events"; then exit 173; fi
awk '/^MemAvailable:/ {exit !($2>262144)}' /proc/meminfo || exit 174
[[ $(df -Pk /tmp | awk 'END{print $4}') -gt 131072 ]] || exit 175
[[ $(df -Pk /dev/shm | awk 'END{print $4}') -gt 8192 ]] || exit 176
[[ $(wc -l < "$root/cgroup.procs") -lt 32 ]] || exit 177
