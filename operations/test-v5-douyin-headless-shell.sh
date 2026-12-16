#!/usr/bin/bash
set -euo pipefail
runtime=/opt/xj-v5-douyin-browser-1.66.0
binary=$(cat /opt/xj-v5-douyin-reference-v1/headless-shell.path)
[[ "$binary" == "$runtime"/browsers/* && -x "$binary" ]] || exit 185
result=$(mktemp)
trap 'rm -f "$result"' EXIT
timeout 32 systemd-run --quiet --wait --pipe --collect \
 -p DynamicUser=yes -p PrivateTmp=yes -p ProtectHome=yes -p NoNewPrivileges=yes \
 -p IPAddressDeny=any -p IPAddressAllow=localhost \
 /usr/bin/node-22 -e '
 const {chromium}=require(process.argv[1]);
 const url="https://www.douyin.com/video/7718793752344928427";
 let stage=186;
 setTimeout(()=>{console.log("V5_SHELL "+stage);process.exit(0)},23000).unref();
 (async()=>{
  const b=await chromium.launch({executablePath:process.argv[2],chromiumSandbox:true,headless:true,proxy:{server:"http://127.0.0.1:3436"},timeout:9000});
  stage=187;
  const p=await b.newPage({serviceWorkers:"block"});
  stage=188;
  const r=await p.goto(url,{waitUntil:"commit",timeout:8000});
  if(!r?.ok())throw Error("page");
  stage=189;
  const v=p.locator("video").first();
  await v.waitFor({state:"attached",timeout:6500});
  stage=190;
  await v.evaluate(video=>{video.muted=true;void video.play().catch(()=>{});});
  await p.waitForFunction(()=>[...document.querySelectorAll("video")].some(v=>v.readyState>=2&&v.videoWidth>0),null,{timeout:6500});
  stage=0;
 })().then(()=>{console.log("V5_SHELL "+stage);process.exit(0)},()=>{console.log("V5_SHELL "+stage);process.exit(0)});
 ' "$runtime/playwright-core" "$binary" > "$result" || true
code=$(sed -nE 's/^V5_SHELL (0|18[6-9]|190)$/\1/p' "$result" | tail -1)
[[ -n "$code" ]] || exit 191
exit "$code"
