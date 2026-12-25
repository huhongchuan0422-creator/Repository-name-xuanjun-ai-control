#!/usr/bin/bash
set -euo pipefail
dir=/opt/xj-v5-douyin-browser-1.66.0
node=/usr/bin/node-22
core="$dir/playwright-core"
[[ -d "$core" && -x "$node" && -d "$dir/browsers" ]] || exit 41
shopt -s nullglob
paths=("$dir"/browsers/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell "$dir"/browsers/chromium_headless_shell-*/chrome-linux/headless_shell)
good=()
for path in "${paths[@]}"; do
  [[ -f "$path" && -x "$path" ]] && good+=("$path")
done
[[ ${#good[@]} -eq 1 ]] || exit 42
binary="${good[0]}"
if ldd "$binary" | grep -q 'not found'; then exit 43; fi
# Shared dependency is read-only. No reuse of video browser profiles, services,
# proxies, sessions, cookies, users, or networking policy. Ephemeral unprivileged process.
output="$(timeout 35 systemd-run --quiet --wait --pipe --collect -p DynamicUser=yes -p PrivateTmp=yes -p NoNewPrivileges=yes -p ProtectSystem=strict -p ProtectHome=yes --setenv=HOME=/tmp "$node" -e '
const {chromium}=require(process.argv[1]);
(async()=>{
 const browser=await chromium.launch({executablePath:process.argv[2],chromiumSandbox:true,headless:true,timeout:10000});
 try{
  const context=await browser.newContext();
  const page=await context.newPage();
  const resp=await page.goto("https://register.ccopyright.com.cn/registration.html#/registerSoft",{waitUntil:"domcontentloaded",timeout:15000});
  if(!resp||resp.status()!==200){console.log("HTTP_REJECTED");return}
  if(new URL(page.url()).hostname!=="register.ccopyright.com.cn"){console.log("ORIGIN_UNEXPECTED");return}
  const selector=page.getByText(/计算机软件著作权|软件著作权|著作权登记|登录|注册/).first();
  try{await selector.waitFor({state:"visible",timeout:6500});}catch{}
  const v=await page.locator("body").innerText({timeout:3000});
  if(/GeoBL|403 Forbidden/i.test(v)){console.log("HTTP_REJECTED");return}
  if(v.trim().length>5 && /计算机软件著作权|软件著作权|著作权登记|登录|注册/.test(v)) console.log("VISIBLE_PUBLIC_PAGE");
  else console.log("PUBLIC_HTML_ONLY");
 }finally{await browser.close();}
})().catch(e=>{console.log("LAUNCH_OR_NAVIGATION_FAILED")});
' "$core" "$binary" 2>/dev/null)" || exit 44
case "$output" in
  VISIBLE_PUBLIC_PAGE) exit 0 ;;
  HTTP_REJECTED) exit 45 ;;
  ORIGIN_UNEXPECTED) exit 46 ;;
  PUBLIC_HTML_ONLY) exit 47 ;;
  *) exit 48 ;;
esac
