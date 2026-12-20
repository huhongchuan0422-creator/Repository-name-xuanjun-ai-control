#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,re,subprocess,stat,tempfile,time,signal,fcntl
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
assert (b/'current').resolve()==live
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert conf.resolve()==conf and conf.is_file()
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
job='pr122-orbit-fit-aa03fe80cede'
p=Path('/var/lib/xj-cloud-release-intake')/job
area=b/'public-deltas'/job
key='global-orbit/orbit-e799.css'
src=live/'public'/key
dest=area/key
assert src.resolve()==src and sha(src.read_bytes())=='72767defef536d2872b3fd879f12dfb38295d2eeaa4fe7ecdd276f1be1726803'
pin='aa03fe80cede8123cbfc77abb26cd5d01b1f78ce37edbdc0c235f1ba1d9f8a8c'
assert p.resolve()==p and dest.resolve()==dest

import zlib,base64
data=src.read_bytes()+zlib.decompress(base64.b64decode('eNqtV8tu4zYU3ecrCBQB7BlLEfWyIwGDWXTTfXdFF5RFy5zRCxJjOxXy772XomRKfsQddBFbpshz3+cwTy9fyO+s3ScVa1JyEPxYV40kOXuv3qRN/ihlI8pWbElTHVuyZSXJ4Insqgb2NBknkp8kYWVKZMPKNmdSVGVrky8vT98Lngq2KERpHUUq9xHZhLQ+Lbsn8hur6y4VbQ12oqwRaYwfluQFrEhuobGIvcmKqA+AKNhp4QZOfVrRXbMk53f4EaONPRfZXkbUcQ772UIKK0l1slrxjyizKKmalDcWrMQ1S1Nccohrh8Hh+NH79m3PGWzpNMTcxjZnRb3wN+BNaG8O+1UIj8sRLKhPxIkzVoPt+qQhif2zFu19xNAHxFc7BETq+AhZQI5FGTlTbIBEtA5N9CfRFXo4rmhoOuIQalMVFG4ndvteJFXe9dXoD3ounPTtNZj0VRATh+ZvB6S2YHm+Uo9Jl4uSj8m2XXfIod1KlvFbETsxy0VWWi3Pd1ErGy63e4RXh+CsSHk3xIFpJI6R02vtAn1B4G9iQwEC0jc7yavtzxWgN6JWeQtVZcy3X/uvwaolqzra9LvUC7J3NQA8dbuqlNhQXKeK+kMJVBqnSfEQpBApsfmBl7JLKimrAnJgOOthXGaZ6XN8NkLd3hMFkuVVwv9k2YDj+cZRD45ujM1bwGiqvB02+94cqRsnJXiOYdq5jKzgmVjhs2q1oZiYuUl3rLE7KMVu9d1zt6rEUTOajVE+iCw+U4LC30JKYB6h8rIda/6qz+gJ0C0Aq7EeX2UFFtsqh0gOrFlYFk8zvozvEMu2yt+Kso00ozhnNtHtKGBrG/UeKX/XWAm/H2PTUWgaBta6iwnF/KOb09rFP95aKXbvfb/zMp3jQaH6X+hwp7zunY3oi0XPRHA9nobXnMkFdVaTyJbxmSIg8Ss7CLFDqR5lbXEL1N+ZtdJshAfWLh7wsLoI5RuRYGMBgE7WDK+niMspwZaxN2sEDS7nRJHHBCa5hEC/gNeArVfulUhI8lfKJLMwP+X2/e9uVojLyVQNXrLDJ3SPriM1h67JsZ4m5AGEJG8wZmVnTPJkyi9dcIOPp49LtezFUknrAio67F+HjqGhhn4djo+JaE9UlyI6kz7DZz80Ztk34tWaZmwNnRtbZwSyxn0GXRgW1O/gcuC62fthJMJRbftDV7sa8XGL5j5TZLQYTMw/Jg7BKO6qe8wqKwJ+oKj9KqWvr7qon1DCrcEPZnM/z8MDlIj6eYMIZ2jRnrWL6ZAtRwu7nJ8mEBBKI81kjGFvxla+qgA95Q9l3gzN9IsZcq8xoy7Tw3VyAmP4hgvOdbMuKGjgPBP4VqYco+9AelfTHjToXtVALcAA97/mvHTWzpnEN8O15162DS+meu76qBGhD8TqrQPNrIabE59tZWtCmXcuZdOLmxHpzIS+at0dStwNF6milu8T6jHf/0Iv6Lu6eU2b8/Z4bTPI/fY96+6NLRicNUgR2mvKisOlr2dZfQOABUNmTJp2H+3mIWOuKSWPiAfd/Gfx8F4NRXDvikfgza6xN8Qj8O9VyvWvGLxeIs+5UyLX/0SD/LMGDUp3VXvwZTjVg9lQ6sqM9VqP/yf/b3Lw8fQvcfaLrQ=='))
assert sha(data)==pin
p.mkdir(exist_ok=True,mode=0o700)
assert p.stat().st_uid==0 and not p.stat().st_mode&0o077
before=conf.read_bytes()
line=b'location = /global-orbit/orbit-e799.css { limit_except GET { deny all; } try_files /global-orbit/orbit-e799.css =404; }'
assert before.count(line)==1
after=before.replace(line,line.replace(b'try_files',b'root '+str(area).encode()+b'; try_files'))
for folder in (area,dest.parent):
 if not folder.exists():folder.mkdir();folder.chmod(0o755)
 assert folder.stat().st_uid==0 and not folder.stat().st_mode&0o022
for path,blob in [(dest,data),(p/'before',before),(p/'after',after)]:
 if not path.exists():
  with path.open('xb') as f:f.write(blob);f.flush();os.fsync(f.fileno())
 assert path.resolve()==path and path.read_bytes()==blob
dest.chmod(0o644)
main=Path('/etc/nginx/nginx.conf').read_text()
pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pattern,main))==1
includes='\n'.join('    include '+str(p/'after' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
(p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'full.conf')],capture_output=True,check=True)
assert before==conf.read_bytes()
(p/'ok').write_text(sha(after))
PY
