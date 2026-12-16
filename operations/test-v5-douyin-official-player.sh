#!/usr/bin/bash
set -euo pipefail
egress=xj-v5-douyin-reference-egress.service
unit=/etc/systemd/system/$egress
runtime=/opt/xj-v5-douyin-browser-1.66.0
binary=$(cat /opt/xj-v5-douyin-reference-v1/headless-shell.path)
[[ "$binary" == "$runtime"/browsers/* && -x "$binary" ]] || exit 193
backup=$(mktemp -d /var/backups/v5-douyin-embed.XXXXXXXX)
cp "$unit" "$backup/egress.service"
line=$(grep '^ExecStart=' "$unit")
if [[ " $line " != *" open.douyin.com "* ]]; then
  sed -i '/^ExecStart=/s/$/ open.douyin.com lf-developer-cdn.open-douyin.com/' "$unit"
  if ! systemd-analyze verify "$unit" || ! systemctl daemon-reload || ! systemctl restart "$egress"; then
    install -m 0644 "$backup/egress.service" "$unit"
    systemctl daemon-reload
    systemctl restart "$egress"
    exit 194
  fi
fi
result=$(mktemp)
trap 'rm -f "$result"' EXIT
timeout 34 systemd-run --quiet --wait --pipe --collect \
 -p DynamicUser=yes -p PrivateTmp=yes -p ProtectHome=yes -p NoNewPrivileges=yes \
 -p IPAddressDeny=any -p IPAddressAllow=localhost \
 /usr/bin/node-22 -e '
 const {chromium}=require(process.argv[1]);let stage=195;
 const finish=()=>{console.log("V5_EMBED "+stage);process.exit(0)};
 setTimeout(finish,27000).unref();
 (async()=>{
  const b=await chromium.launch({executablePath:process.argv[2],chromiumSandbox:true,headless:true,proxy:{server:"http://127.0.0.1:3436"},timeout:9000});
  stage=196;
  const p=await b.newPage({serviceWorkers:"block"});
  stage=197;
  const r=await p.goto("https://open.douyin.com/player/video?vid=7718793752344928427&autoplay=0",{waitUntil:"commit",timeout:8000});
  if(!r?.ok())throw Error("page");
  stage=198;
  const v=p.locator("video").first();
  await v.waitFor({state:"attached",timeout:6500});
  stage=199;
  await v.evaluate(video=>{video.muted=true;void video.play().catch(()=>{});});
  await p.waitForFunction(()=>[...document.querySelectorAll("video")].some(v=>v.readyState>=2&&v.videoWidth>0),null,{timeout:6500});
  stage=0;
 })().then(finish,finish);
 ' "$runtime/playwright-core" "$binary" > "$result" || true
code=$(sed -nE 's/^V5_EMBED (0|19[5-9])$/\1/p' "$result" | tail -1)
[[ -n "$code" ]] || exit 200
exit "$code"
