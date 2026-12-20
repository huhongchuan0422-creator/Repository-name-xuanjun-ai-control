#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,json,zlib,base64,hashlib,tempfile,subprocess
from pathlib import Path
root=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf/preview')
index=root/'index.html'
old=index.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
if sha(old)!='b1ec16cac91491fa352e5cdc6d673321541a5d4f6bf4dda3206ded15e619bab7':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
assets,updates=json.loads(base64.b64decode('W1tbImFwcC5qcyIsIjhjYWNiYWE3ZjRkZjJmMTA0ZTBhZjljMDAwMTgxZmQ5MDIyOGI5ZjRiZGFmYmZlMmI2MGRkMjA1ZjI3NzlmNTciLCJkb2N1bWVudC50aXRsZT0n5ou+6ZmG5Lyg5aqSIMK3ICciLCJkb2N1bWVudC50aXRsZT0n5ou+6ZmG5Lyg5aqSIMK3IOinhumikeW3peWFt+ezu+e7nyDCtyAnIiwiYXBwLTg0ZmEyMzExLmpzIiwiODRmYTIzMTEzZjBhNzlmMjQ5YjUwZTlkNDUyYzgzYjkyNzlkYWYxMzhjNTE1NDlhOTRlZDg0NTExZTAxNTI5ZiJdLFsiZHJhZnQtdWktMWJjYjE2OGYuanMiLCIxYmNiMTY4ZjFmNmMzYTdmNzUwOGJiMDUyYzg1ZTc2ODIzM2U5YTZhODdmNjFmMWZjYTg2OWU0ZTQ4ODYzNDQ0IiwiJ+WGheWuueW3peS9nOWPsCciLCIn6KeG6aKR5bel5YW357O757ufJyIsImRyYWZ0LXVpLTE2YzE5NjQwLmpzIiwiMTZjMTk2NDA0MjU4NGUzMTYxZmZhZGQ5OGIyMGIyN2ExMDMxZTNlNGQ4NDA4YzQzMmUxOGY4ZWVhOTQwYmUzYiJdLFsidmlkZW8teGozLWE3YjczZWRmLmpzIiwiYTdiNzNlZGY3MDE5OTUwMDFiOTgxMmVlN2FmOWZmNjhlMjBjZGQ5N2E3YjM0NTdlZDk3ODUyZjEwYjNiNzY5OSIsIueOhOmSp0FJ5pawIMK3IOinhumikeW3peS9nOWPsCIsIueOhOmSp0FJ5pawIMK3IOinhumikeW3peWFt+ezu+e7nyIsInZpZGVvLXhqMy0wMGU1ZmNhNy5qcyIsIjAwZTVmY2E3M2JkZTA0YjhlMTA3ZjJkYmEwYmRmNjdkMDk3ODFlYjJmZWFlNGNlN2ViZGZiMGQ5MTZmNDVmZjQiXV0sW1si6Ieq5aqS5L2T5Yib5L2c5LiO6L+Q6JClPC90aXRsZT4iLCLop4bpopHlt6Xlhbfns7vnu588L3RpdGxlPiJdLFsiPGI+5YaF5a655bel5L2c5Y+wPC9iPiIsIjxiPuinhumikeW3peWFt+ezu+e7nzwvYj4iXSxbIuWGheWuuei/kOiQpeW3peS9nOWPsCIsIuinhumikeW3peWFt+ezu+e7nyJdLFsic3JjPVwiYXBwLmpzXCIiLCJzcmM9XCJhcHAtODRmYTIzMTEuanNcIiJdLFsic3JjPVwiZHJhZnQtdWktMWJjYjE2OGYuanNcIiIsInNyYz1cImRyYWZ0LXVpLTE2YzE5NjQwLmpzXCIiXSxbInNyYz1cInZpZGVvLXhqMy1hN2I3M2VkZi5qc1wiIiwic3JjPVwidmlkZW8teGozLTAwZTVmY2E3LmpzXCIiXV1d'))
for name,orig,find,to,dest,digest in assets:
 raw=(root/name).read_bytes()
 if sha(raw)!=orig or raw.count(find.encode())!=1:sys.exit(32)
 data=raw.replace(find.encode(),to.encode())
 if sha(data)!=digest:sys.exit(33)
 subprocess.run(['node-22','--check','-'],input=data,check=True)
 write(root/dest,data)
 if read(dest)!=data:sys.exit(34)
new=old
for a,b in updates:
 if new.count(a.encode())!=1:sys.exit(35)
 new=new.replace(a.encode(),b.encode())
if sha(new)!='b7b25bbb65d61bc1b525faa8d3ba81983f0a9ca276ff80f6f8a0969123a3f31b':sys.exit(38)
backup=Path(tempfile.mkdtemp(prefix='v5-system-name-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
PY

