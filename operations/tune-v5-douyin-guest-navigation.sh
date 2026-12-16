#!/usr/bin/bash
set -euo pipefail
root=/opt/xj-v5-douyin-reference-v1
backup=$(mktemp -d /var/backups/v5-douyin-guest.XXXXXXXX)
cp "$root/douyin-guest-inspector.cjs" "$backup/guest.cjs"
/usr/bin/python3 - "$root/douyin-guest-inspector.cjs" <<'PY'
from pathlib import Path
import os,sys,tempfile,subprocess
p=Path(sys.argv[1])
s=p.read_text()
rows={
 "const context = await browser.newContext({serviceWorkers: 'block'});":
 "const context = await browser.newContext({serviceWorkers: 'block'});\n    process.stderr.write('V5_DOUYIN_DETAIL_CONTEXT\\n');",
 'const page = await context.newPage();':
 "const page = await context.newPage();\n      process.stderr.write('V5_DOUYIN_DETAIL_PAGE\\n');",
 "await page.goto(source.href, {waitUntil: 'domcontentloaded', timeout: 30000});":
 "await page.goto(source.href, {waitUntil: 'commit', timeout: 18000});\n      process.stderr.write('V5_DOUYIN_DETAIL_NAVIGATED\\n');",
 'const detail = (await (await observed).json()).aweme_detail;':
 "const detail = (await (await observed).json()).aweme_detail;\n      process.stderr.write('V5_DOUYIN_DETAIL_RESPONSE\\n');",
 """      await context.close().catch(() => {});""":
 """      const closing=context.close().catch(()=>{});
      const limit=AbortSignal.timeout(2500);
      if(!limit.aborted)await Promise.race([closing,new Promise(resolve=>limit.addEventListener('abort',resolve,{once:true}))]);"""
}
for a,b in rows.items():
 assert s.count(a)==1,a
 s=s.replace(a,b)
subprocess.run(['/usr/bin/node-22','--check','-'],input=s.encode(),check=True)
with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as out:
 out.write(s.encode())
 os.fchmod(out.fileno(),0o644)
os.replace(out.name,p)
PY
systemctl restart xj-v5-douyin-reference-source.service || {
 install -m 0644 "$backup/guest.cjs" "$root/douyin-guest-inspector.cjs"
 systemctl restart xj-v5-douyin-reference-source.service
 exit 58
}
