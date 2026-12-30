#!/usr/bin/bash
set -eu
umask 077
test "$(id -u)" = 0
/usr/bin/python3.11 -IB - <<'PY'
"""Short, pin-bound mutual TLS check. No application payload or routing."""
from hashlib import sha256
from ipaddress import IPv4Address
import json,os,socket,ssl,stat,subprocess,sys,threading,time
from pathlib import Path

ROOT=Path('/var/lib/xj-model-intake-pki')
PINS={'sh':'5e72f748e5e0e87d3c51bac179d60c17f0a693f5ed11875cd0bd86c8613be9c5',
      'uk':'cb269bb91bcbb2f3c6203322d076450336f000279d96600ddc29809749a8a42d'}
ROLES={'uk':('status','scope'),'sh':('scope','status')}
MARK=b'K'


def need(ok):
    if not ok:
        raise ValueError('PAIR_INPUT')


def checked(p,directory=False,private=False):
    s=p.lstat()
    need(p.resolve(strict=True)==p and s.st_uid==os.geteuid())
    if directory:
        need(stat.S_ISDIR(s.st_mode) and not s.st_mode&0o022)
    else:
        need(stat.S_ISREG(s.st_mode) and s.st_nlink==1 and 0<s.st_size<=65536
             and not s.st_mode&(0o077 if private else 0o022))
    return p


def destination(raw,pin):
    der=ssl.PEM_cert_to_DER_cert(raw.decode('ascii'))
    need(sha256(der).hexdigest()==pin and ssl.DER_cert_to_PEM_cert(der).encode()==raw)
    proc=subprocess.run(['/usr/bin/openssl','x509','-noout','-ext','subjectAltName'],
        input=raw,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=2,
        env={'LC_ALL':'C','PATH':'/usr/bin:/bin'})
    fields=proc.stdout.decode('ascii').splitlines()
    prefix='IP Address:'
    need(proc.returncode==0 and len(fields)==2 and fields[1].strip().startswith(prefix))
    ip=IPv4Address(fields[1].strip()[len(prefix):])
    need(ip.is_global and not ip.is_multicast and not ip.is_reserved)
    return str(ip)


def context(root,site,role,server,ca):
    kind='server' if server else 'client'
    directory=checked(root/(site+'-'+role+'-'+kind+'-v1'),True)
    ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER if server else ssl.PROTOCOL_TLS_CLIENT)
    ctx.minimum_version=ssl.TLSVersion.TLSv1_2
    ctx.verify_mode=ssl.CERT_REQUIRED
    ctx.load_verify_locations(cadata=ca)
    ctx.load_cert_chain(checked(directory/(kind+'.crt')),checked(directory/(kind+'.key'),private=True),
                        password=lambda:b'')
    return ctx


def load(site):
    need(os.geteuid()==0 and site in ROLES and stat.S_IMODE(checked(ROOT,True).stat().st_mode)==0o700)
    other='sh' if site=='uk' else 'uk'
    peer=checked(ROOT/('peer-'+other+'-'+PINS[other]),True)
    data=checked(peer/'trust.json').read_bytes()
    need(sha256(data).hexdigest()==PINS[other])
    trust=json.loads(data)
    configs=[]
    for kind,role in zip(('client','server'),ROLES[site]):
        row=trust[kind]
        need(row['role']==other+'-'+role)
        ca=checked(peer/(role+'.ca')).read_bytes()
        need(ca==row['ca_pem'].encode('ascii'))
        configs.append((context(ROOT,site,role,kind=='client',row['ca_pem']),row['leaf_sha256']))
    host=destination(checked(peer/'server.crt').read_bytes(),trust['server']['leaf_sha256'])
    return host,configs


def remaining(end):
    left=end-time.monotonic()
    if left<=0:
        raise TimeoutError
    return min(3,left)


def exchange(sock,config,end,host=None,phase=None):
    ctx,pin=config
    if phase is None:phase=[None]
    phase[0]='HANDSHAKE'
    sock.settimeout(remaining(end))
    with ctx.wrap_socket(sock,server_side=host is None,server_hostname=host) as tls:
        if sha256(tls.getpeercert(binary_form=True)).hexdigest()!=pin:
            return 'PIN_MISMATCH'
        if host is not None:
            phase[0]='MARK_WRITE'
            tls.settimeout(remaining(end))
            tls.sendall(MARK)
        phase[0]='MARK_READ'
        tls.settimeout(remaining(end))
        if tls.recv(2)!=MARK:
            return 'MARK_MISMATCH'
        if host is None:
            phase[0]='MARK_WRITE'
            tls.settimeout(remaining(end))
            tls.sendall(MARK)
    return 'OK'


def attempt(listener,config,end,target=None):
    first='ACCEPT' if listener is not None else 'CONNECT'
    last=first+'_TIMEOUT'
    while time.monotonic()<end:
        phase=[first]
        try:
            if listener is not None:
                listener.settimeout(remaining(end))
                conn,_=listener.accept()
                with conn:
                    last=exchange(conn,config,end,phase=phase)
            else:
                with socket.socket(socket.AF_INET,socket.SOCK_STREAM) as conn:
                    conn.settimeout(remaining(end))
                    conn.connect(target)
                    last=exchange(conn,config,end,target[0],phase)
            if last=='OK' or target is not None:
                return last
        except ssl.SSLError:
            last='TLS_REJECTED'
            if target is not None:
                return last
        except (socket.timeout,TimeoutError):
            if phase[0]!=first or last.startswith(first):
                last=phase[0]+'_TIMEOUT'
        except OSError:
            if phase[0]!=first or last.startswith(first):
                last=phase[0]+'_IO'
        if target is not None:
            time.sleep(max(0,min(1,end-time.monotonic())))
    return last


def run(site,port=28444):
    result={'site':site if site in ROLES else 'invalid','inbound':'INPUT_ERROR','outbound':'INPUT_ERROR'}
    end=time.monotonic()+34
    try:
        need(type(port) is int and 1024<=port<=65535)
        host,(server,client)=load(site)
        with socket.socket(socket.AF_INET,socket.SOCK_STREAM) as listener:
            listener.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
            listener.bind(('',port))
            listener.listen(4)
            result.update(inbound='ACCEPT_TIMEOUT',outbound='CONNECT_TIMEOUT')
            def outgoing():
                try:
                    result['outbound']=attempt(None,client,end,(host,port))
                except Exception:
                    result['outbound']='TLS_ERROR'
            worker=threading.Thread(target=outgoing,daemon=True)
            worker.start()
            try:
                result['inbound']=attempt(listener,server,end)
            finally:
                worker.join(max(0,end-time.monotonic())+0.3)
    except OSError:
        result['inbound']='LOCAL_IO'
    except Exception:
        result['inbound']='INPUT_ERROR'
    return result.copy()



import tempfile
site='sh'
path=Path('/var/lib/xj-model-intake-public')
need(path.resolve(strict=True)==path and path.stat().st_uid==0 and not path.stat().st_mode&0o022)
start=int(time.time())
result=run(site,28444)
result.update(start=start,end=int(time.time()))
data=json.dumps(result,sort_keys=True).encode()
with tempfile.NamedTemporaryFile(dir=path,delete=False) as f:
    f.write(data)
    f.flush()
    os.fchmod(f.fileno(),0o644)
    os.fsync(f.fileno())
os.replace(f.name,path/(site+'-service-check.json'))
if result['inbound']!='OK' or result['outbound']!='OK':
    raise SystemExit(71)
PY
