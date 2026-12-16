#!/usr/bin/bash
set -euo pipefail
dir=/opt/xj-v5-douyin-browser-1.66.0
export PLAYWRIGHT_BROWSERS_PATH="$dir/browsers"
binary=$(/usr/bin/node-22 -e 'process.stdout.write(require(process.argv[1]).chromium.executablePath())' "$dir/playwright-core")
[[ "$binary" == "$dir"/browsers/* && -x "$binary" ]] || exit 51
mapfile -t missing < <(ldd "$binary" | awk '/=> not found/ {print $1}')
if ((${#missing[@]})); then
  caps=()
  for lib in "${missing[@]}"; do
    [[ "$lib" =~ ^lib[A-Za-z0-9_.+-]+\.so(\.[0-9]+)*$ ]] || exit 52
    caps+=("$lib()(64bit)")
  done
  timeout 90 /usr/bin/dnf -y --disablerepo=docker-ce-stable install "${caps[@]}" || exit 53
fi
ldd "$binary" | grep -q 'not found' && exit 54
"$binary" --version >/dev/null || exit 55
timeout 25 systemd-run --quiet --wait --pipe --collect \
  -p DynamicUser=yes -p PrivateTmp=yes -p NoNewPrivileges=yes \
  /usr/bin/node-22 -e '
    const {chromium}=require(process.argv[1]);
    (async()=>{const b=await chromium.launch({executablePath:process.argv[2],chromiumSandbox:true,headless:true,timeout:12000});
    try{const p=await b.newPage();await p.goto("about:blank");}finally{await b.close();}})()
    .catch(()=>{process.exitCode=1;});' "$dir/playwright-core" "$binary" || exit 56
