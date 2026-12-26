#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import subprocess,json,hashlib,stat,os,re
result={}
def flag(name,fn):
    try:result[name]=bool(fn())
    except Exception:result[name]=False
def service(name):
    try:
        fields=['LoadState','ActiveState','MainPID','WorkingDirectory']
        args=['/usr/bin/systemctl','show',name+'.service','--no-pager']
        r=subprocess.run(args+['--property='+','.join(fields)],stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL,timeout=6,encoding='utf8')
        return dict(x.split('=',1) for x in r.stdout.splitlines() if x.split('=',1)[0] in fields)
    except Exception:return {}
def listening(pid,path):
    if not pid.isdigit() or int(pid)<2 or not P(path).is_socket():return False
    proc=P('/proc')/pid
    wanted=set()
    with (proc/'net/unix').open('rt',errors='ignore') as f:
        for line in f:
            item=line.split()
            if len(item)==8 and item[7]==path and item[4]=='0001' and int(item[3],16)&65536:
                wanted.add(int(item[6]))
    if not wanted:return False
    for fd in (proc/'fd').iterdir():
        try:
            st=fd.stat()
            if stat.S_ISSOCK(st.st_mode) and st.st_ino in wanted:return True
        except OSError:pass
    return False
def manifest(base):
    try:
        f=base/'CUSTOMER_MANIFEST.json'
        if f.resolve()!=f or not f.is_file():return {}
        files=json.loads(f.read_bytes())['files']
        rows={r['path']:r for r in files}
        return rows if len(rows)==len(files) else {}
    except Exception:return {}
def source(base,rows,name):
    key='scripts/'+name+'.py'
    f=base/key
    if f.resolve()!=f or not f.is_file() or f.stat().st_size>3000000:return b''
    body=f.read_bytes()
    row=rows.get(key,{})
    if row.get('size')!=len(body) or row.get('sha256')!=hashlib.sha256(body).hexdigest():return b''
    return body
def routes():
    # Only the deployed first-party HTTPS vhost and locally included route snippets.
    conf=P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
    seen=set()
    def extract(file):
        if file in seen or len(seen)>24 or file.resolve()!=file or not file.is_file() or file.stat().st_size>2097152:return ''
        seen.add(file)
        lines=[]
        with file.open('rt',errors='ignore') as fh:
            for ln in fh:
                row=ln.split('#',1)[0].strip()
                m=re.fullmatch(r'include\s+(/etc/nginx/(?:snippets|conf[.]d|includes)/[A-Za-z0-9_./-]+[.]conf);',row)
                if m and '..' not in m[1]:lines.append(extract(P(m[1])))
                elif row.startswith(('location ','proxy_pass ','server_name ')) or '}' in row:lines.append(row)
        return '\n'.join(lines)
    try:
        v=extract(conf)
        result['https_vhost']=bool(re.search(r'server_name\s+[^;]*\bxuanjunai[.]xin\b',v))
        blocks=re.findall(r'location\s*=\s*/customer/center/api/enterprise\s*[{]([^}]*)[}]',v)
        result['single_enterprise_location']=len(blocks)==1
        if len(blocks)!=1:return ''
        matched=re.findall(r'proxy_pass\s+http://unix:(/run/[a-zA-Z0-9._/-]+)\s*;',blocks[0])
        return matched[0] if len(matched)==1 else ''
    except Exception:
        result['https_vhost']=False
        result['single_enterprise_location']=False
        return ''
active=routes()
ng=service('nginx')
result['nginx_active']=ng.get('ActiveState')=='active'
shared='/run/xuanjun-customer-api/enterprise.sock'
direct='/run/xuanjun-enterprise-api/http.sock'
center='/run/xuanjun-customer-api/http.sock'
result['configured_shared']=active==shared
result['configured_dedicated']=active==direct
result['configured_center']=active==center
for key,unit in [('center','xuanjun-customer-center'),('dedicated','xuanjun-enterprise-api')]:
    info=service(unit)
    base=P('/usr/local/lib')/unit
    pid=info.get('MainPID','')
    result[key+'_loaded']=info.get('LoadState')=='loaded'
    result[key+'_active']=info.get('ActiveState')=='active'
    flag(key+'_runtime_root',lambda:pid.isdigit() and int(pid)>1 and (P('/proc')/pid/'cwd').resolve()==base)
    for label,path in [('shared',shared),('dedicated',direct),('center',center)]:
        flag(key+'_listens_'+label,lambda:listening(pid,path))
    rows=manifest(base)
    result[key+'_manifest']=bool(rows)
    names=['enterprise_accounts','enterprise_services','enterprise_ledger','enterprise_native_transport','cases_route',
           'case_market','enterprise_case_provider','community_saas_finance_authority','pr122_customer_http','enterprise_listener']
    files={}
    for name in names:
        try:files[name]=source(base,rows,name)
        except Exception:files[name]=b''
        result[key+'_'+name]=bool(files[name])
    result[key+'_finance_matches']=hashlib.sha256(files['community_saas_finance_authority']).hexdigest()=='1b5a07369cc4cfd50796e54dc64414a5684afd6ac4c4a0decf96112e8c90bfb1'
    result[key+'_dispatch']=b'cases_route.dispatch(' in files['pr122_customer_http']
    result[key+'_shared_entry']=b'serve_with_enterprise(' in files['pr122_customer_http']
    result[key+'_gateway_bound']=all(b'enterprise_case_provider' in files[f] for f in ['enterprise_accounts','enterprise_services','case_market','cases_route'])
assert result['nginx_active'] and result['https_vhost']
if result['configured_shared'] and result['center_listens_shared'] and result['center_active'] and result['center_manifest']:raise SystemExit(0)
if result['configured_dedicated'] and result['dedicated_listens_dedicated']:raise SystemExit(73)
if result['configured_center'] and result['center_listens_center']:raise SystemExit(74)
raise SystemExit(75)
PY
