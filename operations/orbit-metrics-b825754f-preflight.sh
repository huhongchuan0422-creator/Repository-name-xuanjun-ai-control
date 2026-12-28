#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,os,json,subprocess,base64,zlib,hashlib
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
p=Path('/var/lib/xj-cloud-release-intake/pr122-orbit-metrics-b825754f')
p.mkdir(mode=0o700,exist_ok=True)
assert p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&0o077
b=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','8','https://xuanjunai.xin/global-orbit/orbit-e799.js'])
assert hashlib.sha256(b).hexdigest()=='7693f67db15b6cc96880a06b8dfe4a4f8340bd9c85bb90bbefac7689babb9295'
lines=b.splitlines(True)
for i,j,data in reversed(json.loads(zlib.decompress(base64.b64decode('eNqVVs2O2zYQfhUh24JiTMn/Xq9UbZAmQbuHtEC3PTk+0BJtMStTAknZVgwDOfZQoO0jFOilh6aXArn1kFcp0vYxOqTktZ1gU3SBlSVyOPPNN3+cTHoD4pj/exnTzkLma50+ppWKzsNnYl6KWPNcOAXlQn9mN90NeZHi7TPhxLlQ2mFZ9JGLzuqTjs+Wha4QJkkU50XlYqI0lTra+FypkiX+nIvkSiRs466iy9VlB4e3mvL5XDEdPaU69Zd04/Y73gFPreeTzoNOYN+Ozq1oVjIFJuJ8WYAXYEVlPGZurRCw0Cri0aVga+cx1cw1D7+gUjF34y+YYBIWkocat3rjccf8eW7vwquPexzfH48Gdhn7Or+6/vJaSy4WLm7MDEm3dsMwqHNNM4ulFFodIHk1Sl+ypIQzLiUzHF3S1owcUwC8N3JLWrgiurTqWpHABBg5UNMldgOTYmM8G7V656P7vH20Xyk/Y2KhU68LUlUEusZ9T9w/H7VBwFhkGYApMhqzRynPEsmEi0NYVLrKmB8r9TXb6AglXIFQFcwztgnNw0u4ZDYtgjjPyqUIn5dK83nlgQ+aCR3E8GAypBlfCI9rtlQQM8l0nIYLWgTDYhMWNEmAw2AM77N84yn+wnzOcpkw6cEKOpCSMppESR6XS9Drx5JBtJ5kzHy5AG+FcGhEPgjc2B2BrWNMDcw5oDb2WdDtFY2Lawny5mFhWO20KJhIXPdF+gD9/ftv/7z66e2r7/769gcHBejRPsoOwi0xd+vg2LjOc+nWbghIcGdyTvqdqS2fxrvZna7NSq1zAd7NfF0VLNovmG/w8FHNdiRaFtPbn38BJAmyVp3Zu2xAqHIZcJEyyXVY8xx0i42j8ownztlgdN67GDUbnqQJL9VJpIAbxzA4o/ENlGUpkgC1IEWj6FCkD9BZdzwcjBNAoiUVCooMIB4wMf1QQ/GAI8xFVHLqFZIpxRJEmqI6VYiN87mIoc5uIhcKZnvUoUT4Xlvahcexmlm7u9tEUqvFHWR/ce2iVOsiaLfX67W/7vu5XLR7UPJtOIQIMk+rDV7ecWPF2fpTSFiCOk7HgQ7iXHRA1gqexmDNE50G3U7nY4DJF6kOxibjllx4zXcfvlH4vg2ZZwwM8OWdKCyZGZ2xDJnaN+3DXREOlEH3czluIQeZ1Fxh7D/PuXARgWStU3Tf5SHSrqYLQkGtwtumv99NmUEh6JJBmGP2zVdXBA7j8JDxNw4HpVYZO4V7U9uY3ExropqAMRxCmyglNKddUzump1ZN5QyGZNyfYgMTFdDqENlCEj4dgWdVC33eG/cQjAmZ37AAnfUuBsNR14TOrngJVSmVklaQmwNngHbW91pXnlUZF8DwtgBqtApOGSw2lkCCWjDRDgQCfwdzw3FM5/ODORtrFPT8IZnzLAuQyMFAbRS0g2tPaJzuLWyNm3Fk0cRcxiba23gTWMskrgJrmMig32g7uxiwAdjbYaL/R4CQ5hp041CftJDbFHnzep8lYbwPisa7owk1z3P9H83YiHywGb87Lyw8b8b0mjFx3I+7RT0HDinFTSqYQX7NtDvpHI+5KcaWRtAm7kRoNk1xws+HGajUhE8bXxoizCG8qydns2S6DQGWiZEzLMH2vSlxJv0ucfo9uFW9f3UK9yJ9EDEXLwfuT8CX5MXt9ekEWz1yfv3j7fc/Om2nnjp/vnwJeXxl71SweDuAzDpuTbrEzpn9LeIwIsy0slNKlUt3fykjwnjeBsfr1dtLC2zskx0Uv3lttVv8038BJdWJ3A==')))):
 lines[i:j]=[data.encode()]
new=b''.join(lines)
assert hashlib.sha256(new).hexdigest()=='b825754f5cf38e1777512314a42caa78c5649fab15a66818ee462bf32e7d141a'
for name,body in [('before.js',b),('after.js',new)]:
 f=p/name
 if not f.exists():f.write_bytes(body)
 assert f.resolve()==f and f.read_bytes()==body
import re,sys,traceback
sys.excepthook=lambda *a:sys.exit(100+traceback.extract_tb(a[2])[-1].lineno)
c=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert c.resolve()==c and c.stat().st_uid==0 and not c.stat().st_mode&0o022
cfg=c.read_text()
anchor='location = /api/public/task-center/overview/v1 {'
assert cfg.count(anchor)==1 and '/api/public/task-center/issued/v1' in cfg
m=re.search(r'location = /global-orbit/orbit-e799\.js\s*\{([^\n]+)',cfg)
assert m
def stop(code):raise SystemExit(code)
a=re.search(r'root\s+([^;]+);',m[1])
if not a:stop(44)
prefix=Path(a[1].strip())
js=prefix/'global-orbit/orbit-e799.js'
if not js.is_absolute() or not js.is_relative_to('/var/www/wenwenwenyiyiyi.work/public-deltas'):stop(42)
if js.resolve()!=js or js.read_bytes()!=(p/'before.js').read_bytes():stop(43)
area=Path('/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-metrics-b825754f')
area.mkdir(exist_ok=True,mode=0o755)
assert area.resolve()==area and area.stat().st_uid==0 and not area.stat().st_mode&0o022
area.chmod(0o755)
new=area/'global-orbit/orbit-e799.js'
new.parent.mkdir(mode=0o755,exist_ok=True)
assert new.parent.resolve()==new.parent and new.parent.stat().st_uid==0
new.parent.chmod(0o755)
data=(p/'after.js').read_bytes()
assert hashlib.sha256(data).hexdigest()=='b825754f5cf38e1777512314a42caa78c5649fab15a66818ee462bf32e7d141a'
if not new.exists():new.write_bytes(data)
assert new.resolve()==new and new.read_bytes()==data
new.chmod(0o644)
route='/api/public/task-center/issued/v1'
ca=next(str(x) for x in [Path('/etc/pki/tls/certs/ca-bundle.crt'),Path('/etc/ssl/certs/ca-certificates.crt')] if x.is_file())
pub=json.loads(subprocess.check_output(['/usr/bin/curl','--noproxy','*','-fsS','--max-time','10','https://task-center.xuanjunai.xin'+route]))
assert pub.get('scope')=='issued-tickets' and pub['coverageVerified'] is False and pub['schemaVersion']==1
+ca+""";
        proxy_ssl_verify on;
        proxy_ssl_verify_depth 4;
        proxy_connect_timeout 4s;
        proxy_read_timeout 7s;
        proxy_pass https://task-center.xuanjunai.xin;
    }
    """
after=cfg[:m.start(1)]+m[1].replace(str(prefix),str(area))+cfg[m.end(1):]

assert after.count('root '+str(area)+';')==1
for n,v in [('before',cfg),('after',after)]:
 q=p/n
 if not q.exists():q.write_text(v)
 assert q.read_text()==v
main=Path('/etc/nginx/nginx.conf').read_text()
pat=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pat,main))==1
inc='\n'.join('    include '+str(p/'after' if x==c else x)+';' for x in sorted(c.parent.glob('*.conf')))
(p/'full.conf').write_text(re.sub(pat,lambda _:inc,main))
subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'full.conf')],capture_output=True,check=True)
assert c.read_text()==cfg
(p/'ok').write_text(hashlib.sha256(after.encode()).hexdigest())
PY
