#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,os,json,subprocess,base64,zlib,hashlib
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
p=Path('/var/lib/xj-cloud-release-intake/pr122-orbit-activity-1969b54e')
p.mkdir(mode=0o700,exist_ok=True)
assert p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&0o077
import re,sys,traceback
sys.excepthook=lambda *a:sys.exit(100+traceback.extract_tb(a[2])[-1].lineno)
c=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert c.resolve()==c and c.stat().st_uid==0 and not c.stat().st_mode&0o022
cfg=c.read_text()
anchor='location = /api/public/task-center/overview/v1 {'
assert cfg.count(anchor)==1 and '/api/public/task-center/activity/v1' not in cfg
m=re.search(r'location = /global-orbit/orbit-e799\.js\s*\{([^\n]+)',cfg)
assert m
def stop(code):raise SystemExit(code)
a=re.search(r'root\s+([^;]+);',m[1])
if not a:stop(44)
prefix=Path(a[1].strip())
js=prefix/'global-orbit/orbit-e799.js'
if not js.is_absolute() or not js.is_relative_to('/var/www/wenwenwenyiyiyi.work/public-deltas'):stop(42)
if js.resolve()!=js or js.read_bytes()!=(p/'before.js').read_bytes():stop(43)
area=Path('/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-activity-1969b54e')
area.mkdir(exist_ok=True,mode=0o755)
assert area.resolve()==area and area.stat().st_uid==0 and not area.stat().st_mode&0o022
area.chmod(0o755)
new=area/'global-orbit/orbit-e799.js'
new.parent.mkdir(mode=0o755,exist_ok=True)
assert new.parent.resolve()==new.parent and new.parent.stat().st_uid==0
new.parent.chmod(0o755)
data=(p/'after.js').read_bytes()
assert hashlib.sha256(data).hexdigest()=='1969b54e1de9f21b71f30573a0d4a090d59202fe63d2e2751962ddd80f0e03a1'
if not new.exists():new.write_bytes(data)
assert new.resolve()==new and new.read_bytes()==data
new.chmod(0o644)
route='/api/public/task-center/activity/v1'
ca=next(str(x) for x in [Path('/etc/pki/tls/certs/ca-bundle.crt'),Path('/etc/ssl/certs/ca-certificates.crt')] if x.is_file())
pub=json.loads(subprocess.check_output(['/usr/bin/curl','--noproxy','*','-fsS','--max-time','10','https://task-center.xuanjunai.xin'+route]))
assert set(pub)=={'schemaVersion','generatedAt','nodes','transfers'} and pub['schemaVersion']==1
block="""location = /api/public/task-center/activity/v1 {
        if ($request_method != GET) { return 405; }
        if ($args != "") { return 400; }
        proxy_pass_request_headers off;
        proxy_pass_request_body off;
        proxy_set_header Content-Length "";
        proxy_set_header Host task-center.xuanjunai.xin;
        proxy_ssl_server_name on;
        proxy_ssl_name task-center.xuanjunai.xin;
        proxy_ssl_trusted_certificate """+ca+""";
        proxy_ssl_verify on;
        proxy_ssl_verify_depth 4;
        proxy_connect_timeout 4s;
        proxy_read_timeout 7s;
        proxy_pass https://task-center.xuanjunai.xin;
    }
    """
after=cfg[:m.start(1)]+m[1].replace(str(prefix),str(area))+cfg[m.end(1):]
after=after.replace(anchor,block+anchor)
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