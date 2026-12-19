#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,http.client,json,os,re,socket,stat,subprocess,tempfile,time,zipfile
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
pin='575a0ee71aebac2b7ab08efdca45bba02bd7c088691b771ef0a0ce331bda4223'
manifest={"customer/workspace/geo/app.js":"625df7d5927f0bfec34ffbd35e8186db9be3e2b10c1271c7661ec92433462507","customer/workspace/geo/detail-pages.js":"e420f0595845bb7f2e50beba7bc93ac88455c7d5a46110dea5aabdfbb3f91a4a","customer/workspace/geo/ecosystem.css":"7b3ed7c4fc836377a352bbfd5d741db89c54343472076201fa90bfedf9bbb41c","customer/workspace/geo/index.html":"4af13f587fbdf487286df70b0ed2cfc9e1f565d3c1e4bed0e164b2e0a09493be","customer/workspace/geo/readability.css":"d6b51ce6f136439f357deac61849bc49e0b25ae4c6b35c6d01482b4f9d6d350f","customer/workspace/geo/src/api.js":"cb498455af688d7e1c68ce8032e42a9ec22aff6945f30256e3c8c0c559d17eef","customer/workspace/geo/src/geo-v4-http-service.js":"a0fffcb85b73f08c7f9d63afab9f2b9767eeebb0149049b2fcd15c12c9ac3ac9","customer/workspace/geo/src/geo-v4-runtime.js":"fa6da0f137022eb2fac477d60723d32e1c4498c8912505cdfe0876d8f8246eef","customer/workspace/geo/src/geo.js":"00a7d890bbfa74657cc1ea10a7ca1a040c74e8c8dce55aab9aa6ba4b87568eee","customer/workspace/geo/styles.css":"80f5292f8060b2d2574d3f336308bf46075d193d215de85dbc1cf111ea792132"}
job='pr122-locale21-'+pin[:12]
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=conf.read_bytes()
prefix='/customer/workspace/geo/'
ng='/usr/sbin/nginx'
data={}
stage='archive'
def note(state):
 fd=os.open('/tmp/'+job+'-plan2.jsonl',os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o644)
 os.fchmod(fd,0o644)
 with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state=state,status=data,current=sha(conf.read_bytes())))+'\n')
def test(cfg):
 result=subprocess.run([ng,'-t','-c',str(cfg)],capture_output=True,timeout=25)
 assert result.returncode==0
try:
 src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
 assert src.resolve()==src and sha(src.read_bytes())==pin
 z=zipfile.ZipFile(src)
 assert set(z.namelist())==set(manifest) and len(z.infolist())==len(manifest)==10
 assert sum(i.file_size for i in z.infolist())<400000
 with tempfile.TemporaryDirectory(prefix='xj-geo-isolated-') as name:
  t=Path(name);t.chmod(0o711)
  for k,digest in manifest.items():
   assert k.startswith(prefix[1:]) and '..' not in k and re.fullmatch('[a-z0-9./-]+',k)
   blob=z.read(k);assert sha(blob)==digest
   out=t/'content'/k
   out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(blob);out.chmod(0o444)
  for p in (t/'content').rglob('*'):
   if p.is_dir():p.chmod(0o555)
  (t/'content').chmod(0o555)
  data['files']=10
  stage='scope'
  head="""add_header Cache-Control "private, no-store, max-age=0" always;
 add_header X-Robots-Tag "noindex, nofollow, noarchive" always;
 add_header X-Content-Type-Options nosniff always;
 add_header Referrer-Policy same-origin always;
 add_header Content-Security-Policy "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'" always;
 autoindex off; etag off; if_modified_since off; """
  urls={'/'+k:k for k in manifest}
  urls[prefix]=prefix[1:]+'index.html'
  def make(folder):
   lines=['location = '+u+' { '+head+'limit_except GET { deny all; } root '+str(folder)+'; try_files /'+k+' =404; }' for u,k in sorted(urls.items())]
   return '\n'.join(lines+['location '+s+' { '+head+'return 404; }' for s in ['= '+prefix[:-1],'^~ '+prefix]])+'\n'
  block=make(Path('/var/lib/xuanjun-geo-static')/pin)
  data['rule']=sha(block.encode())
  assert sha(before)==Path('/var/lib/xj-cloud-release-intake/pr122-locale21-e45e68bcf894/ok').read_text()
  prior=block.replace(pin,'0f0cdd50f4b612a76f26494c1494f18637b01ee57f96c0740933f5c40fbbf9f9')
  assert sha(prior.encode())=='41cd3b01e192aa4db701d20b65d984295911c044cf45ae968bdaf251d539f7c8'
  assert before.count(prior.encode())==1
  candidate=before.replace(prior.encode(),block.encode(),1)
  assert candidate.replace(block.encode(),prior.encode(),1)==before
  stage='configuration'
  main=Path('/etc/nginx/nginx.conf').read_text()
  pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
  assert len(re.findall(pattern,main))==1
  (t/'candidate').write_bytes(candidate)
  inc='\n'.join('    include '+str(t/'candidate' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
  (t/'full').write_text(re.sub(pattern,lambda _:inc,main))
  test(t/'full')
  data['candidate']=sha(candidate)
  stage='headers'
  cfg=subprocess.run([ng,'-T'],capture_output=True,check=True).stdout.decode()
  loc=re.findall(r'location\s+[^{};]*?/customer/center/[^;{}]*\{([^{}]*)\}',cfg)
  loc=[v for v in loc if 'proxy_pass ' in v]
  assert loc
  for v in loc:
   off=bool(re.search(r'proxy_pass_request_headers\s+off',v))
   headers=['x-xj-geo-tab','sec-fetch-site','sec-fetch-mode','sec-fetch-dest','x-csrf-token']
   pairs=dict(re.findall(r'proxy_set_header\s+(\S+)\s+([^;]+);',v.lower()))
   flags=[pairs.get(k,'').strip('"')=='$http_'+k.replace('-','_') if k in pairs else not off for k in headers]
   data['headers']=[len(loc),off,flags]
   assert all(flags)
  stage='loopback'
  with socket.socket() as sock:
   sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
  route=make(t/'content').replace('autoindex off;','add_header X-Check-Args $args always;autoindex off;')
  server='location ^~ /customer/workspace/ { return 418; } location ^~ /customer/center/ { return 204; } location / { return 404; }'
  def run(extra):
   cfg=t/'local'
   cfg.write_text('pid '+str(t/'test.pid')+'; error_log stderr; events {} http { access_log off; include /etc/nginx/mime.types; server { listen 127.0.0.1:'+str(port)+'; '+server+extra+' } }')
   proc=subprocess.Popen([ng,'-c',str(cfg),'-g','daemon off;'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
   try:
    time.sleep(1)
    assert proc.poll() is None
    def get(u,m='GET'):
     c=http.client.HTTPConnection('127.0.0.1',port,timeout=8)
     try:
      c.request(m,u);r=c.getresponse();return r,r.read()
     finally:c.close()
    assert get('/customer/center/')[0].status==204 and get('/customer/workspace/admin')[0].status==418
    if not extra:
     assert get(prefix)[0].status==418
     return
    for u,k in urls.items():
     r,b=get(u+'?project=isolated')
     data['last']=[k.split('/')[-1],r.status,sha(b)==manifest[k],r.getheader('X-Check-Args')=='project=isolated']
     assert r.status==200 and sha(b)==manifest[k] and r.getheader('X-Check-Args')=='project=isolated'
     assert 'no-store' in r.getheader('Cache-Control','') and 'noindex' in r.getheader('X-Robots-Tag','')
     assert r.getheader('Content-Type','').split(';')[0] in {'html':['text/html'],'css':['text/css'],'js':['application/javascript','text/javascript']}[k.split('.')[-1]]
    data['ok']=len(urls)
    for path in ['src/','foo.html','missing.js','app.js.bak','geo-site-public-search.json']:
     assert get(prefix+path)[0].status==404
    assert get(prefix,'POST')[0].status==403 and get(prefix+'src/api.js','PUT')[0].status==403
    assert get(prefix,'HEAD')[0].status==200
    data['denied']=7
   finally:
    proc.terminate();proc.wait(timeout=30)
  run(route)
  stage='rollback'
  run('')
  assert all(sha((Path('/var/lib/xuanjun-geo-static')/'0f0cdd50f4b612a76f26494c1494f18637b01ee57f96c0740933f5c40fbbf9f9'/k).read_bytes())==sha(zipfile.ZipFile(src.parent/('ops-0f0cdd50f4b612a76f26494c1494f18637b01ee57f96c0740933f5c40fbbf9f9.zip')).read(k)) for k in manifest)
  assert conf.read_bytes()==before
  data['rollback']=True
 note('verified')
except BaseException as exc:
 import traceback
 data['error']=[type(exc).__name__,traceback.extract_tb(exc.__traceback__)[-1].lineno]
 note(stage)
 raise
PY
