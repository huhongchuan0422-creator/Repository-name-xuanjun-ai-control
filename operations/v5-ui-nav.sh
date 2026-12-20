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
if sha(old)!='b7b25bbb65d61bc1b525faa8d3ba81983f0a9ca276ff80f6f8a0969123a3f31b':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
files,updates=json.loads(zlib.decompress(base64.b64decode('eNp9VltvG8cV/ivEoMDawNKc+8UlCejRQNH2nauHuUrr8KLuLqWmQYAAsQ05TiXbKZq4VZLagO2mRR0ZKSInTtL/Imgp618Uu0vaZKzobc9853zfOTNnzuxgMAB6a6stadCYIHTleg5isLBIgFqogKkyDHrlKMNWEqOwUE4HRKRliFGlFfVOUoaQh4hhFUBckyJHtIIQN6QLyxLvLBbBQxKYUYbYoLm2xATBKKIaSU5ZpSqdoJA6hxwXmEkQDwagSIuhvxqdPnt4evfWyYv/lP/7MALxYvnVs59Of3wWgfV4ANLCj/Krg0hbO5mOizyKo9HE+WH1UXg9iuIomw59ZU5zveGjdRBfELS+Qpr57dTvRHGU203vpsPV6LfRt7UqthWd4093ozgqv/um3D989d8n5f5RzXmOT4POa10wva7t+OBJFEdr11qzgz+XHz2ck/wMnv3zYfnFnZMXe62131+bcyzvaavTes0AYtBotTqtlbg66uyD27M7X614N0tvu/7qPVOML0Wz25+UP3xQRZQffTW7fSeKEzDZ8uO1PE/zQo+LS5cTEEdbWTrS2bvR5fdBDOZFzs/t+MHTqobdu+W9z05e7JW7t8qjx/NCz3eZff7h2YO780Jnu/dO/3aj/Pujs8++rGpa5QHxLzo0LDWHnYzzopVNpoXPeyAGO+nYTXaubKfOT36rt9MNXaSTce935rq3xZWQef8nf+m9BOhFkQm4moDTvRtn95+uXZv99TABcQJ29HDoG2j2l2/PPvm23D88ebF3dv95+fHN2sPbSQ2XN5+XL78vbz4/+f7fNZD7okjHG3mNNudVr8+7p1leapwabLqi0Vs+rgb0I+OzObq6BTW+NdRFmGSjJp+mb5d03SgdN0XWfVXe3Sv3DxPw/uVfr+7d+nq1n5kfO5+1p2nbaYUI164ZGgsLI+ooERZrRoN2niBpAjdUIxUC90hJGDTEsBpUkEtDIK0GFQXxEnVgIjjJbUO9sDDTDhvjLUOBGikxtzAEEzjDVEghAsOEOkukV0IxbLVgXAikQTyeDodV8juT7J0wnOy07eYktb6S8sxTwY1ppBYW0hIaRDHEliullLCIE+IQw157TBwNKjDuHHdeUOlU0IZxakXVYOdoSMG4RfNyFpYTPBhBiSFUIgKtpJRaSwmzShKsFVeaSxIkglZIoil30DBll8rZZu3cZ9uVih8X2btt6wWkTpJGaGEZ7xmyNljEJOVUMcugFsJhqZFEylEog1LGaOONwcZwJjA2yIL4bQVGuEfYwUZhYXHOEOSYCQt94FZrzBVjUHHMoJDQQ64p9sRIjYNinnHlSWBc1C9FdxP1X0+lbmcT9UFcL650egM0PVhf3vYfr5M2hJ4Fq0WTzsIixnlIjfQIioCd0dC4wIWDSkjkDQ5ee2q98MYFA51CPFAWQtWDb6g19dL4MK90YXFSHR/FAgbKMMIkcIs0ot5K6wILDnlGrTcUOoaRMlIFz4hCIB7UuQ/A8cGTNyO12zHTopiM65LT0UYrz2wvAR2d577IOybTY9cmELaFCIZjYoxQ6MqON1sJaO2krtjsJUDSBLQ2fbqxWfQSQHECWnpYfa5Mrf4brWoPuy7dbtmhzvNeUvdsvqWtr9zyLT1+jehtXeislf9hqrMKRbzbqRz6VXy/a/qzOz+dPbh18sM/yn/d73ZMv5uP9HDYf/X01tmje+XR4/Lm0ek3L09fftntNEi3U0euqIymhXcJ6B9/fGNBX3stHpRuk3krdb2lyfwbPR3bTZ8loDUZ22Fq3+md80C1dJbq9lAbP+wloHnTymePZrtH5dHjkx8Pyv3DtWvl19+9+vrzKoODJ606t/7SGc0zenNUTVLnbFQC+rMvPp1HLBybM/3Zz1sCQLyELP2BJctR547bpdhzZ+YKw8Uzb4nq4sG1wnnR4FlivGh6rPKdd6GXic67lRXD+vr/AYLxCSc=')))
for src,orig,dest,digest,changes in files:
 raw=(root/src).read_bytes()
 if sha(raw)!=orig:sys.exit(32)
 if src.startswith('video-xj3-'):
  data=(root/dest).read_bytes()
 else:
  data=raw
  if changes is None:data=data.replace('管理中心'.encode(),'设置中的“模型与 API”'.encode())
  else:
   for a,b in changes:
    if data.count(a.encode())!=1:sys.exit(33)
    data=data.replace(a.encode(),b.encode())
 if sha(data)!=digest:sys.exit(34)
 subprocess.run(['node-22','--check','-'],input=data,check=True)
 write(root/dest,data)
 if read(dest)!=data:sys.exit(35)
new=old
for a,b in updates:
 if new.count(a.encode())!=1:sys.exit(38)
 new=new.replace(a.encode(),b.encode())
if sha(new)!='db5f79245f94ab0cfdd70828373ebf06984b6b5074e46d44cc139d33f8eceb33':sys.exit(39)
backup=Path(tempfile.mkdtemp(prefix='v5-single-nav-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
PY

