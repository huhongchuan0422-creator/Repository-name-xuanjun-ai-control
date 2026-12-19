"""Compare independent public search samples; never count them as model answers."""
from datetime import datetime, timezone
import hashlib
import json
from urllib.parse import urlsplit

from scripts.pr122_customer_core import private_path


def question_id(value):
    if type(value) is int and value>0:
        return 'GEO-XJ-%03d'%value
    if isinstance(value,str) and value and len(value)<=128:
        return value
    raise ValueError('SEARCH_ID')


def summarize(raw, host):
    data=json.loads(raw)
    stamp=datetime.strptime(data['observed_at'],'%Y-%m-%d %H:%M:%S UTC').replace(tzinfo=timezone.utc)
    rows={}
    for item in data['results']:
        key=question_id(item['id'])
        sources=item['sources']
        if key in rows or not isinstance(sources,list) or not 1<=len(sources)<=100:
            raise ValueError('SEARCH_SAMPLE_MISSING_OR_DUPLICATE')
        matches=set()
        for url in sources:
            if not isinstance(url,str) or any(c.isspace() for c in url) or '\\' in url:
                raise ValueError('SEARCH_URL')
            u=urlsplit(url)
            if u.scheme not in ('http','https') or not u.hostname or u.username is not None or u.password is not None:
                raise ValueError('SEARCH_URL')
            if u.hostname==host and u.port in (None,443) and u.scheme=='https':
                matches.add(u.path or '/')
        rows[key]=(item['prompt'],len(sources),matches)
    return {'at':int(stamp.timestamp()),'source_sha256':hashlib.sha256(raw).hexdigest()},rows


def compare(before, after, targets, host):
    old,a=summarize(before,host)
    new,b=summarize(after,host)
    if old['at']>=new['at'] or not a or a.keys()!=b.keys() or not a.keys()<=targets.keys():
        raise ValueError('SEARCH_SCOPE')
    rows=[]
    for key,(prompt,n,links) in a.items():
        target=targets[key]
        text,m,current=b[key]
        if prompt!=text or prompt!=target['prompt']:
            raise ValueError('SEARCH_PROMPT')
        path=target['path']
        rows.append(dict(id=key,prompt=prompt,group=target['group'],path=path,
                         before=n,after=m,old_host=bool(links),new_host=bool(current),
                         old_page=path in links,new_page=path in current))
    return validate(dict(kind='PUBLIC_SEARCH',host=host,before=old,after=new,rows=rows),host)


def validate(data,host):
    import re
    if (type(data)!=dict or set(data)!={'kind','host','before','after','rows'}
            or data['kind']!='PUBLIC_SEARCH' or data['host']!=host
            or type(data['rows'])!=list or not 1<=len(data['rows'])<=100):
        raise ValueError('SEARCH_REPORT')
    for pair in (data['before'],data['after']):
        if (type(pair)!=dict or set(pair)!={'at','source_sha256'} or type(pair['at'])!=int
                or not re.fullmatch('[0-9a-f]{64}',pair['source_sha256'])):
            raise ValueError('SEARCH_SOURCE')
    if not 0<data['before']['at']<data['after']['at']<253402300800:
        raise ValueError('SEARCH_DATE')
    ids=set()
    for row in data['rows']:
        if (type(row)!=dict or set(row)!={'id','prompt','group','path','before','after','old_host','new_host','old_page','new_page'}
                or question_id(row['id']) in ids or not isinstance(row['prompt'],str) or not 1<=len(row['prompt'])<=2000
                or row['group'] not in ('brand','category','product')
                or not re.fullmatch(r'/(zh-cn|en)/(projects|about|capabilities)/[a-z0-9/-]+',row['path'])
                or '//' in row['path'] or any(type(row[k])!=int or not 1<=row[k]<=100 for k in ('before','after'))
                or any(type(row[k])!=bool for k in ('old_host','new_host','old_page','new_page'))
                or row['old_page'] and not row['old_host'] or row['new_page'] and not row['new_host']):
            raise ValueError('SEARCH_ROW')
        ids.add(question_id(row['id']))
    return data


def load_trial(center):
    # Only an explicitly deployed aggregate is read. Never expose raw third-party answers.
    try:
        with private_path(center.root/'geo-site-public-search.json').open('rb') as stream:
            raw=stream.read(500001)
        if len(raw)>500000:
            return None
        report=validate(json.loads(raw),'xuanjunai.xin')
        return report if report['after']['at']<=center.now() else None
    except (ValueError,OSError,TypeError,KeyError,RecursionError):
        return None
