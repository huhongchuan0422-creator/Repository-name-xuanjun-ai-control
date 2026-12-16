#!/usr/bin/bash
set -euo pipefail
runtime=/opt/xj-v5-douyin-browser-1.66.0
export PLAYWRIGHT_BROWSERS_PATH="$runtime/browsers"
browser=$(/usr/bin/node-22 -e 'process.stdout.write(require(process.argv[1]).chromium.executablePath())' "$runtime/playwright-core")
[[ -x "$browser" ]] || exit 111
timeout 35 systemd-run --quiet --wait --pipe --collect \
 -p DynamicUser=yes -p PrivateTmp=yes -p ProtectHome=yes -p NoNewPrivileges=yes \
 -p IPAddressDeny=any -p IPAddressAllow=localhost \
 /usr/bin/node-22 -e '
 const {chromium}=require(process.argv[1]);
 (async()=>{
  const browser=await chromium.launch({executablePath:process.argv[2],chromiumSandbox:true,headless:true,proxy:{server:"http://127.0.0.1:3436"},timeout:9000});
  try{
   const page=await browser.newPage();
   const result=await page.goto("https://www.douyin.com/video/7355643569257991461",{waitUntil:"commit",timeout:9000});
   if(!result?.ok()){process.exitCode=2;return;}
   await page.waitForFunction(()=>[...document.querySelectorAll("video")].some(v=>v.readyState>=2&&v.videoWidth>0&&Number.isFinite(v.duration)),null,{timeout:12000});
  }finally {await browser.close();}
 })().catch(()=>{process.exitCode=1;});
 ' "$runtime/playwright-core" "$browser" || exit 112
