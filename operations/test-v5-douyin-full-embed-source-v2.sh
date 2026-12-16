#!/usr/bin/bash
set -euo pipefail
runtime=/opt/xj-v5-douyin-browser-1.66.0
root=/opt/xj-v5-douyin-reference-v1
export PLAYWRIGHT_BROWSERS_PATH="$runtime/browsers"
binary=$(/usr/bin/node-22 -e 'process.stdout.write(require(process.argv[1]).chromium.executablePath())' "$runtime/playwright-core")
[[ -x "$binary" ]] || exit 225
result=$(mktemp)
trap 'rm -f "$result"' EXIT
timeout 41 systemd-run --quiet --wait --pipe --collect \
 -p DynamicUser=yes -p PrivateTmp=yes -p ProtectHome=yes -p NoNewPrivileges=yes \
 -p IPAddressDeny=any -p IPAddressAllow=localhost \
 --setenv HTTPS_PROXY=http://127.0.0.1:3436 \
 /usr/bin/node-22 --use-env-proxy -e '
 const {chromium}=require(process.argv[1]);
 const {makeDouyinGuestInspector}=require(process.argv[3]+"/douyin-guest-inspector.cjs");
 const {readDouyinReferenceSource}=require(process.argv[3]+"/douyin-reference-source.cjs");
 const {createHash}=require("node:crypto");
 let stage=226;
 const done=()=>{console.log("V5_FULL "+stage);process.exit(0)};
 setTimeout(done,34000).unref();
 (async()=>{
  const env={...process.env};delete env.HTTPS_PROXY;const b=await chromium.launch({env,executablePath:process.argv[2],chromiumSandbox:true,headless:true,proxy:{server:"http://127.0.0.1:3436"},timeout:15000});
  stage=227;
  const wrapped={newContext:async opts=>{const c=await b.newContext(opts);stage=228;
   const np=c.newPage.bind(c);c.newPage=async()=>{const p=await np();stage=229;return p};
   c.on("response",r=>{const u=new URL(r.url());if(u.origin==="https://open.douyin.com"&&u.pathname==="/player/video"&&r.ok())stage=Math.max(stage,230);
    if(u.hostname==="www.douyin.com"&&u.pathname==="/aweme/v1/web/aweme/detail/"&&r.ok())stage=Math.max(stage,231);});return c;}};
  const inspect=makeDouyinGuestInspector(wrapped);
  const v=await readDouyinReferenceSource("https://www.douyin.com/video/7356906132482428172",{
   inspectPublicVideo:async(...a)=>{const x=await inspect(...a);if(x?.allowDownload===true)stage=232;return x;},
   signal:AbortSignal.timeout(24000)});
  console.log("V5_MEDIA "+v.bytes.length+" "+createHash("sha256").update(v.bytes).digest("hex"));
  stage=0;
 })().then(done,done);
 ' "$runtime/playwright-core" "$binary" "$root" > "$result" || true
code=$(sed -nE 's/^V5_FULL (0|22[6-9]|23[0-2])$/\1/p' "$result" | tail -1)
[[ -n "$code" ]] || exit 233
[[ "$code" == 0 ]] || exit "$code"
read -r bytes digest <<<"$(sed -nE 's/^V5_MEDIA ([0-9]+ [a-f0-9]{64})$/\1/p' "$result" | tail -1)"
[[ "$bytes" -gt 50000 && "$digest" =~ ^[a-f0-9]{64}$ ]] || exit 234
state=/var/lib/xj-v5-douyin-full-embed
install -d -m 0700 "$state"
printf '%s\n' "$bytes" > "$state/bytes"
printf '%s\n' "$digest" > "$state/sha256"
