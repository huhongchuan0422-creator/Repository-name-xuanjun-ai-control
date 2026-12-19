"""Notify IndexNow about verified, recently changed public pages.

Run from the website owner's trusted job. Default mode only reads public URLs.
See https://www.indexnow.org/documentation and https://www.indexnow.org/faq.
"""
import argparse
import concurrent.futures
import datetime
import http.client
import json
import os
import re
import sqlite3
import socket
import ssl
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.robotparser import RobotFileParser

from scripts.pr122_customer_geo_site import read_site, site_target, public_address


def get_file(host, path, limit):
    address = public_address(host)
    conn = http.client.HTTPSConnection(host, timeout=15)
    try:
        with socket.create_connection((address,443),timeout=15) as sock:
            conn.sock=ssl.create_default_context().wrap_socket(sock,server_hostname=host)
        conn.request('GET', path, headers={'User-Agent':'Xuanjun-GEO/1.0'})
        response = conn.getresponse()
        data = response.read(limit + 1)
        if response.status != 200 or len(data) > limit:
            raise ValueError('PUBLIC_FILE_UNAVAILABLE')
        return data
    finally:
        conn.close()


def public_path(url, host):
    parsed = site_target(url)
    path = parsed.path
    if (parsed.netloc != host or url != 'https://' + host + path
            or not re.fullmatch(r'/[a-zA-Z0-9_./-]*', path)
            or '..' in path or '//' in path
            or set(path.lower().split('/')) & {'admin','account','api','customer','delivery',
                                              'preview','previews','login','workspace','private'}):
        raise ValueError('PUBLIC_PATH_REQUIRED')
    return path


def prepare(host, pages, fetch=get_file, reader=read_site):
    if not re.fullmatch(r'[a-z0-9][a-z0-9.-]+[a-z0-9]', host):
        raise ValueError('HOST_REQUIRED')
    if not 1 <= len(pages) <= 10000:
        raise ValueError('CHANGESET_SIZE')
    targets = {}
    for page in pages:
        url = page['url']
        public_path(url, host)
        if (str(page['status']) != '200' or page['self_canonical'] is not True
                or page['in_sitemap'] is not True or page['meta_noindex'] is not False
                or not re.fullmatch('[0-9a-f]{64}', page['sha256'])):
            raise ValueError('UNVERIFIED_PAGE')
        if targets.setdefault(url, page['sha256']) != page['sha256']:
            raise ValueError('CONFLICTING_PAGE_DIGEST')
    rules = RobotFileParser()
    rules.parse(fetch(host, '/robots.txt', 512000).decode('utf-8-sig').splitlines())
    if 'https://' + host + '/sitemap.xml' not in (rules.site_maps() or []):
        raise ValueError('SITEMAP_NOT_DECLARED')
    raw = fetch(host, '/sitemap.xml', 8000000)
    if b'<!DOCTYPE' in raw.upper():
        raise ValueError('INVALID_SITEMAP')
    locs = {n.text for n in ET.fromstring(raw).findall('{*}url/{*}loc')}

    def check(url):
        if url not in locs or not all(rules.can_fetch(bot,url) for bot in ('*','bingbot','Xuanjun-GEO')):
            return 'DISCOVERY_RESTRICTED'
        try:
            page = reader(url)
        except (OSError, http.client.HTTPException, ValueError):
            return 'READ_FAILED'
        if (page.get('http_status') != 200 or not page.get('readable')
                or page.get('canonical') != 'SELF' or page.get('noindex') is not False):
            return 'NOT_INDEXABLE'
        if page.get('html_sha256') != targets[url]:
            return 'CONTENT_CHANGED'
        return 'READY'

    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as workers:
        states = dict(zip(targets,workers.map(check,targets)))
    return [{'url':url,'sha256':digest,'state':states[url]} for url,digest in targets.items()]


def post(payload):
    conn = http.client.HTTPSConnection('api.indexnow.org', timeout=20)
    try:
        conn.request('POST','/indexnow',json.dumps(payload).encode('utf-8'),
                     {'Content-Type':'application/json; charset=utf-8'})
        return conn.getresponse().status
    finally:
        conn.close()


def notify(host, rows, key, db, fetch=get_file, send=post):
    if not re.fullmatch('[a-zA-Z0-9-]{8,128}',key):
        raise ValueError('INVALID_KEY')
    try:
        matches=fetch(host,'/'+key+'.txt',256).decode('utf-8-sig').strip()==key
    except (ValueError,OSError,http.client.HTTPException):
        raise ValueError('OWNERSHIP_UNAVAILABLE') from None
    if not matches:
        raise ValueError('OWNERSHIP_MISMATCH')
    db.execute('CREATE TABLE IF NOT EXISTS notifications(url TEXT,digest TEXT,state TEXT,'
               'attempted_at TEXT,PRIMARY KEY(url,digest))')
    pending=[]
    with db:
        for row in rows:
            if row['state']!='READY':
                continue
            public_path(row['url'],host)
            token=(row['url'],row['sha256'])
            stamp=datetime.datetime.now(datetime.timezone.utc).isoformat()
            if db.execute("INSERT OR IGNORE INTO notifications VALUES(?,?,'UNCONFIRMED',?)",
                          (*token,stamp)).rowcount:
                pending.append(token)
            else:
                row['state']=db.execute('SELECT state FROM notifications WHERE url=? AND digest=?',token).fetchone()[0]
    if not pending:
        return {'attempted':0,'state':'NO_NEW_URLS'}
    urls=[url for url,_ in pending]
    try:
        code=send({'host':host,'key':key,'urlList':urls})
    except (OSError,http.client.HTTPException):
        code=None
    status={200:'RECEIVED',202:'KEY_CHECK_PENDING'}.get(code,'UNCONFIRMED' if code is None else 'HTTP_'+str(code))
    with db:
        db.executemany('UPDATE notifications SET state=? WHERE url=? AND digest=?',
                       [(status,*token) for token in pending])
    attempted=set(pending)
    for row in rows:
        if (row['url'],row['sha256']) in attempted:
            row['state']=status
    return {'attempted':len(urls),'state':status}


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--host',required=True)
    parser.add_argument('--changes',type=Path,required=True)
    parser.add_argument('--submit',action='store_true')
    parser.add_argument('--history',type=Path)
    options=parser.parse_args()
    rows=prepare(options.host,json.loads(options.changes.read_bytes())['pages'])
    result={'host':options.host,'checked_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
            'pages':rows,'state':'READ_ONLY','attempted':0}
    if options.submit:
        if not options.history:
            parser.error('A durable --history is required for submissions')
        db=sqlite3.connect(str(options.history))
        try:
            result.update(notify(options.host,rows,os.environ.get('INDEXNOW_KEY',''),db))
        finally:
            db.close()
    print(json.dumps(result,indent=2))
    if any(r['state'] not in ('READY','RECEIVED','KEY_CHECK_PENDING') for r in rows):
        raise SystemExit(1)


if __name__=='__main__':
    main()
