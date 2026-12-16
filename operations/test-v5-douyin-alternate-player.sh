#!/usr/bin/bash
set -euo pipefail
runtime=/opt/xj-v5-douyin-browser-1.66.0
export PLAYWRIGHT_BROWSERS_PATH="$runtime/browsers"
binary=$(/usr/bin/node-22 -e 'process.stdout.write(require(process.argv[1]).chromium.executablePath())' "$runtime/playwright-core")
[[ -x "$binary" ]] || exit 141
rc=0
timeout 40 systemd-run --quiet --wait --pipe --collect \
 -p DynamicUser=yes -p PrivateTmp=yes -p ProtectHome=yes -p NoNewPrivileges=yes \
 -p IPAddressDeny=any -p IPAddressAllow=localhost \
 /usr/bin/node-22 -e '
 const {chromium}=require(process.argv[1]);
 const samples=["7718793752344928427","7711113008940827574"];
 let reached=0, player=0, decoded=0;
 (async()=>{
  const b=await chromium.launch({executablePath:process.argv[2],chromiumSandbox:true,headless:true,proxy:{server:"http://127.0.0.1:3436"},timeout:10000});
  try{
   await Promise.all(samples.map(async id=>{
    const context=await b.newContext();
    const p=await context.newPage();
    try{
     const r=await p.goto("https://www.douyin.com/video/"+id,{waitUntil:"commit",timeout:10000});
     if(!r?.ok()||new URL(p.url()).pathname!=="/video/"+id)return;
     reached++;
     const v=p.locator("video").first();
     await v.waitFor({state:"attached",timeout:7500});
     player++;
     await v.evaluate(video=>{video.muted=true;void video.play().catch(()=>{});});
     await p.waitForFunction(()=>[...document.querySelectorAll("video")].some(video=>video.readyState>=2&&video.videoWidth>0),null,{timeout:7500});
     decoded++;
    }catch{}
   }));
  }finally{
   console.log("V5_PLAYER_PHASE_"+(decoded?0:player?2:reached?3:4));
   await Promise.race([b.close().catch(()=>{}),new Promise(r=>setTimeout(r,1500))]);
  }
 })().catch(()=>{console.log("V5_PLAYER_PHASE_5");});
 ' "$runtime/playwright-core" "$binary" > /run/xj-v5-douyin-alternate-player-status || rc=$?
[[ "$rc" == 0 ]] || exit 146
case "$(grep -E '^V5_PLAYER_PHASE_[0-5]$' /run/xj-v5-douyin-alternate-player-status | tail -1)" in
 V5_PLAYER_PHASE_0) exit 0 ;;
 V5_PLAYER_PHASE_2) exit 142 ;;
 V5_PLAYER_PHASE_3) exit 143 ;;
 V5_PLAYER_PHASE_4) exit 144 ;;
 *) exit 145 ;;
esac
