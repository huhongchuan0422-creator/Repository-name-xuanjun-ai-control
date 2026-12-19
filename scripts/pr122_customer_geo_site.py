"""Read one public HTTPS page without cookies, redirects or private-network access."""
import hashlib
import http.client
import ipaddress
import re
import socket
import ssl
from html.parser import HTMLParser
from urllib.parse import urljoin, urlsplit


class PublicPage(HTMLParser):
    def __init__(self):
        super().__init__()
        self.canonical = []
        self.directives = []
        self.in_body = False
        self.hidden = 0
        self.has_text = False

    def handle_starttag(self, tag, attrs):
        fields = dict(attrs)
        if tag == 'body':
            self.in_body = True
        if tag in ('script','style','template','noscript'):
            self.hidden += 1
        if tag == 'link' and 'canonical' in (fields.get('rel') or '').lower().split():
            self.canonical.append((fields.get('href') or '').strip())
        if tag == 'meta' and (fields.get('name') or '').lower() == 'robots':
            self.directives.append(fields.get('content') or '')

    def handle_endtag(self, tag):
        if tag == 'body':
            self.in_body = False
        if tag in ('script','style','template','noscript'):
            self.hidden = max(0,self.hidden-1)

    def handle_data(self, text):
        if self.in_body and not self.hidden and text.strip():
            self.has_text = True


def inspect_page(url, content, robots_headers=()):
    parser = PublicPage()
    parser.feed(content.decode('utf-8','replace'))
    parser.close()
    directives = ' '.join([*robots_headers,*parser.directives])
    canonical = 'MISSING'
    if len(parser.canonical)>1:
        canonical = 'MULTIPLE'
    elif parser.canonical and parser.canonical[0]:
        target = urljoin(url,parser.canonical[0])
        canonical = 'SELF' if target==url else 'OTHER'
    return {'readable':parser.has_text,'canonical':canonical,
            'noindex':bool(re.search(r'\b(noindex|none)\b',directives,re.I)),
            'html_sha256':hashlib.sha256(content).hexdigest()}


def public_address(host):
    records = socket.getaddrinfo(host,443,type=socket.SOCK_STREAM)
    addresses = [ipaddress.ip_address(row[4][0]) for row in records]
    if not addresses or any(not ip.is_global or ip.is_multicast or ip.is_reserved
                            or getattr(ip,'ipv4_mapped',None) or getattr(ip,'sixtofour',None)
                            or getattr(ip,'teredo',None) for ip in addresses):
        raise ValueError('GEO_SITE_PUBLIC_HOST_REQUIRED')
    return str(addresses[0])


def site_target(url):
    parsed = urlsplit(url)
    if (parsed.scheme!='https' or not parsed.hostname or parsed.port not in (None,443)
            or parsed.username is not None or parsed.password is not None or parsed.fragment
            or parsed.query or '\\' in url or any(c.isspace() for c in url)):
        raise ValueError('GEO_SITE_HTTPS_REQUIRED')
    return parsed


def read_site(url):
    parsed = site_target(url)
    host = parsed.hostname.encode('idna').decode('ascii')
    address = public_address(host)
    # Connect to the exact validated address and authenticate the original hostname.
    conn = http.client.HTTPSConnection(host,timeout=8)
    try:
        with socket.create_connection((address,443),timeout=8) as sock:
            conn.sock = ssl.create_default_context().wrap_socket(sock,server_hostname=host)
            conn.request('GET',parsed.path or '/',headers={'Accept':'text/html','User-Agent':'Xuanjun-GEO/1.0'})
            response = conn.getresponse()
            result = {'http_status':response.status}
            if response.status!=200 or response.headers.get_content_type()!='text/html':
                return result
            content = response.read(2_000_001)
            if len(content)>2_000_000:
                raise ValueError('GEO_SITE_PAGE_TOO_LARGE')
            result.update(inspect_page(url,content,response.headers.get_all('X-Robots-Tag',[])))
            return result
    finally:
        conn.close()


def check_next_site(center, reader=read_site):
    from scripts.pr122_customer_core import Denied, canonical
    with center.tx():
        scope=getattr(center.geo,'trial',None)
        if scope is not None:
            if not scope['enabled']:return {'state':'IDLE'}
            row=center.db.execute("SELECT * FROM geo_site_checks WHERE state='QUEUED' AND project=? AND actor=?",
                                  (scope['project_id'],scope['owner_id'])).fetchone()
        else:
            row = center.db.execute("SELECT * FROM geo_site_checks WHERE state='QUEUED' ORDER BY rowid LIMIT 1").fetchone()
        if not row:
            return {'state':'IDLE'}
        project_id = row['project']
        try:
            if scope is not None:
                project,_=center.geo.subject(row['actor'],scope,True)
            else:
                project,_,_ = center.project(row['actor'],project_id,('OWNER','EDITOR'))
            brand = center.geo.brand(project)
            url = center.geo.entitlement(project).get('site_check_url')
            if not url or not brand or brand['revision']!=row['revision'] or url.rstrip('/')!=brand['website'].rstrip('/'):
                raise Denied('GEO_SITE_SCOPE_CHANGED')
        except Denied:
            center.db.execute('DELETE FROM geo_site_checks WHERE project=?',(project_id,))
            return {'state':'STOPPED_AUTHORITY'}
        center.db.execute("UPDATE geo_site_checks SET state='RUNNING' WHERE project=?",(project_id,))
    try:
        result = reader(url)
        state = 'READY'
    except (OSError,ValueError,http.client.HTTPException):
        result = {}
        state = 'FAILED'
    with center.tx():
        result['checked_at'] = center.now()
        payload = center.encrypt(canonical(result),'geo-site:'+project_id)
        center.db.execute("UPDATE geo_site_checks SET state=?,payload=? WHERE project=? AND revision=? AND state='RUNNING'",
                          (state,payload,project_id,row['revision']))
    return {'state':state}
