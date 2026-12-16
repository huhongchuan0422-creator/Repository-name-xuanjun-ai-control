#!/usr/bin/bash
set -euo pipefail
root=/opt/xj-v5-douyin-reference-v1
state=/var/lib/xj-v5-douyin-private-trace-v3
install -d -m 0700 "$state"
unit=xj-v5-douyin-media-trace-v3
systemctl is-active --quiet "$unit.service" && exit 0
[[ ! -e "$state/result" ]] || exit 0
/usr/bin/python3 - "$root" <<'PY'
from pathlib import Path
import os,sys,tempfile,subprocess
p=Path(sys.argv[1])/'douyin-reference-source.cjs'
s=p.read_text()
rows={
 '  const observation = await inspectPublicVideo':"  process.stderr.write('V5_DOUYIN_DETAIL_START\\n');\n  const observation = await inspectPublicVideo",
 "  const id = observation?.id;":"  process.stderr.write(observation?.id?'V5_DOUYIN_DETAIL_OK\\n':'V5_DOUYIN_DETAIL_EMPTY\\n');\n  const id = observation?.id;",
 '    const response = await request(media.href, {':"    process.stderr.write('V5_DOUYIN_MEDIA_START\\n');\n    const response = await request(media.href, {",
 "    const location = response.headers.get('location');":"    process.stderr.write('V5_DOUYIN_MEDIA_HTTP_'+response.status+'\\n');\n    const location = response.headers.get('location');",
 '    const bytes = await readLimited(response, maxVideoBytes);':"    const bytes = await readLimited(response, maxVideoBytes);\n    process.stderr.write('V5_DOUYIN_MEDIA_COMPLETE\\n');"}
if 'V5_DOUYIN_DETAIL_START' not in s:
 for a,b in rows.items():
  assert s.count(a)==1
  s=s.replace(a,b)
 subprocess.run(['/usr/bin/node-22','--check','-'],input=s.encode(),check=True)
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(s.encode())
  os.fchmod(f.fileno(),0o644)
 os.replace(f.name,p)
PY
systemctl restart xj-v5-douyin-reference-source.service
systemd-run --quiet --no-block --unit "$unit" -p RuntimeMaxSec=100 -p UMask=0077 \
  /usr/bin/bash -c '
    dir=/var/lib/xj-v5-douyin-private-trace-v3
    prior=$(date -u +"%Y-%m-%d %H:%M:%S")
    rc=0
    http=$(curl -sS --max-time 78 --unix-socket /run/xj-v5-douyin-reference-source.sock \
      -H "Content-Type: application/json" --data "{\"url\":\"https://www.douyin.com/video/7355643569257991461\"}" \
      -o "$dir/body" -w "%{http_code}" http://localhost/reference-source/douyin 2>/dev/null) || rc=$?
    journalctl -u xj-v5-douyin-reference-source.service --since "$prior UTC" --no-pager -o cat \
      | grep -E "^V5_DOUYIN_(DETAIL|MEDIA)_[A-Z0-9_]+$" > "$dir/phases"
    if [[ "$rc" == 0 && "$http" == 200 && $(wc -c < "$dir/body") -gt 50000 && $(dd if="$dir/body" bs=1 count=4 skip=4 status=none) == ftyp ]]; then
      state=/var/lib/xj-v5-douyin-private-probe
      wc -c < "$dir/body" > "$state/bytes"
      sha256sum "$dir/body" | cut -d" " -f1 > "$state/sha256"
      printf "OFFICIAL_MP4\n" > "$state/status.tmp"
      mv "$state/status.tmp" "$state/status"
    fi
    rm -f "$dir/body"
    printf "%s %s\n" "$rc" "$http" > "$dir/result.tmp"
    mv "$dir/result.tmp" "$dir/result"
  '
