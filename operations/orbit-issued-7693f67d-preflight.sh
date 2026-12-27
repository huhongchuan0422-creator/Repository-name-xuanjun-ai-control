#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import fcntl,os,json,subprocess,base64,zlib,hashlib
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
p=Path('/var/lib/xj-cloud-release-intake/pr122-orbit-issued-7693f67d')
p.mkdir(mode=0o700,exist_ok=True)
assert p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&0o077
b=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','8','https://xuanjunai.xin/global-orbit/orbit-e799.js'])
assert hashlib.sha256(b).hexdigest()=='1969b54e1de9f21b71f30573a0d4a090d59202fe63d2e2751962ddd80f0e03a1'
lines=b.splitlines(True)
for i,j,data in reversed(json.loads(zlib.decompress(base64.b64decode('eNrVVm9vGzUY/yqmm3o+5XpN/21dumtUlSEmTRVSC5PI8sK5c3JeLnawfWnSrhJiYgI0hBDSJt6AmIYEEiBAgwETe8FHQUu3fQse25c06ToYvCNScr748fP39/we12oLywEy35mMasSUymkS8TzL1q7wZs5jzQRHPZKx5KLdw31//wpHseBKIx71ovWtvNOgMmRqmzTpRa5pi0rc82dne+tROUBx1K+Gsci5VgEiLRq9TDQNudjF/pxddolUFINQi3Iq4Z9kQ/tgHUmqc8kR7Kg4pR3yBpUKvImiaGF2tg9/ii6FF885PadZ3KZaeWYvFj1Q1aJwhDUZRBRFTZIpavY069A9we3R13c2S+XVSrkMp0B8PZo7U4aPfTm/sOjW8ewsx3EoaYspTSVNIDZwr+bJnHPGW17gxaLThfzRBNYpzcyjSVhm33cJ04VUJhT8VQdVSR5TjFXeCdp+tA7PEgYbtXbdr5rfyhbZ8oOyDz5OGnZ2+6GLODBxFnbrIYWIBxiTgIHCDSnJAMTsExNwmIQZ5S2dgsYlE18hz+3WyB8SNOAwKTXA9PkIs2p8ZKEylQFToIMJhNhiXCINmmGLj6J2OCO8lUMyQ6WJ1Ooy0yn29lLPr3pPr381fO/G4wefP/nuC/THfTT8/ZPh+x8OP/p4+Mv1w1u/Du//+Pjbh/D66MGD4QdO4ubtR799c3j756e37yGv4r0GKhnJzNZmLiXlGnXzRsZUSuWfb3+qCjgjTVRbGSlT7lXk+SVOd5EBH3YSU9ALtbgkYpLRHQDKtpZQOwzRDbAfcgt1txvsGyC9CUCqeBuKkfntFGJNCfMOnklOKnaL7ploniRyWoN+VNRzslX20ui5uTPNkYg470DE4Vs51HGbZjTWQm5kGfZCE+9cQgYKKS0FQM8Pm0JeIHGKMbX4oKGmfb0poFu5Bqu8iSfAVFtcLbG6X0nCLuUJxG8tngbNrUw06A5poQbofEYFIMR1xMRRcxKMYxdzG4kmNM6plhS7OoWWOJVSktkVRClZ16v7p3G75KGQdrp6cMzKlFbWxC/1fQe0tXFWoZUiwDGHIMEjEqqMAbLnuH8iyEeBFQ6dbBXvpVXv8Nb3wzufOUQa7Ll6GizVFoKzwVK5HnZIF3MwW7IHhne/NnJWBJzC467lvh9eFYxjz0DSG7vgMvE3Lgwfvvv0zg2j9LKjFItkk/aCYnxn2ag9vPnOk5/uG1nz9ipQ0ljY8NOE5PDuD0/ufTmSfMWy1ljWkdi4/LZEzylNzbssZBsdMWG95AIs1V4sPeOTJ2UI2mmmHqDawhmYVvCdmWqqtdHuuQAtlu2uJjpXUx7G8EPlNiddOKqrRUs3YdQd0cG0zMm08GKUAFQDRAApMIuKK311kiUrhYKidqMQFmEUL66YEApAdyjYi6MaTA/COtAoCc2Y4W47drjKMwgVWAbGCuNxlidU4TYd+FUzxCvHIrp2zXnij3imGtZAuL7mbGUQK48H/8HYMTvVsFA1YdAaqhRXCxvr0mqAls5NxCqp6sKCRsRkBTWpBsry5kmXzVtij+cttTlb82bG9xjdne8teMF+DPQGeedizq68QLEWJ1lloyGk3rZrO/pFrvE5mOt+EAMjgCaYIKriiQ7Tjrmta8uAsWWLM3Mt6rpBM7oXWerhAC1fy4Eh9JH7L+a3y8hxrxXQN3j9rFP/GIj1GhmnZCja/r5zpl84I8OrSnDoEdifvsf5o7D6a9Be6CAm4Pb+qNOWz0IGzpoMFJfCQnqUoZWVpQCtrCzb8gE5AH0lVKKwQZIWPUYO/4/WO1OGgtufGUW1uclKSBjGMC32TcXHIzdlCdQIRk8TAJtuOsehMRT2D4DqTE1A51icJMmFHiwumcsTRIW9HlOswTKmB7G5NEDZ/50RB9P6XzuJIYU=')))):
 lines[i:j]=[data.encode()]
new=b''.join(lines)
assert hashlib.sha256(new).hexdigest()=='7693f67db15b6cc96880a06b8dfe4a4f8340bd9c85bb90bbefac7689babb9295'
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
assert cfg.count(anchor)==1 and '/api/public/task-center/issued/v1' not in cfg
m=re.search(r'location = /global-orbit/orbit-e799\.js\s*\{([^\n]+)',cfg)
assert m
def stop(code):raise SystemExit(code)
a=re.search(r'root\s+([^;]+);',m[1])
if not a:stop(44)
prefix=Path(a[1].strip())
js=prefix/'global-orbit/orbit-e799.js'
if not js.is_absolute() or not js.is_relative_to('/var/www/wenwenwenyiyiyi.work/public-deltas'):stop(42)
if js.resolve()!=js or js.read_bytes()!=(p/'before.js').read_bytes():stop(43)
area=Path('/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-issued-7693f67d')
area.mkdir(exist_ok=True,mode=0o755)
assert area.resolve()==area and area.stat().st_uid==0 and not area.stat().st_mode&0o022
area.chmod(0o755)
new=area/'global-orbit/orbit-e799.js'
new.parent.mkdir(mode=0o755,exist_ok=True)
assert new.parent.resolve()==new.parent and new.parent.stat().st_uid==0
new.parent.chmod(0o755)
data=(p/'after.js').read_bytes()
assert hashlib.sha256(data).hexdigest()=='7693f67db15b6cc96880a06b8dfe4a4f8340bd9c85bb90bbefac7689babb9295'
if not new.exists():new.write_bytes(data)
assert new.resolve()==new and new.read_bytes()==data
new.chmod(0o644)
route='/api/public/task-center/issued/v1'
ca=next(str(x) for x in [Path('/etc/pki/tls/certs/ca-bundle.crt'),Path('/etc/ssl/certs/ca-certificates.crt')] if x.is_file())
pub=json.loads(subprocess.check_output(['/usr/bin/curl','--noproxy','*','-fsS','--max-time','10','https://task-center.xuanjunai.xin'+route]))
assert pub.get('scope')=='issued-tickets' and pub['coverageVerified'] is False and pub['schemaVersion']==1
block="""location = /api/public/task-center/issued/v1 {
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
