"""GEO domain in the original Center, not a second identity/backend service.
No provider calls. Signed entitlement admission is protected operator-only.
"""
import hashlib
import hmac
import json
import re
import secrets
from datetime import datetime, timezone
from urllib.parse import parse_qsl, urlsplit
from scripts.pr122_customer_core import Denied, Conflict, Unavailable, canonical, identifier, safe_text

ACTIONS = ('SAVE_BRAND', 'REFRESH_DIAGNOSIS', 'ADVANCE_OPTIMIZATION',
           'ADD_VERSION_COMMENT', 'APPROVE_VERSION', 'CREATE_NEXT_ROUND', 'IMPORT_OBSERVATION',
           'SAVE_SAMPLING','GENERATE_DRAFT','SUBMIT_DRAFT')
DDL = '''
CREATE TABLE IF NOT EXISTS geo_authority(project TEXT PRIMARY KEY, revision INTEGER NOT NULL, payload BLOB NOT NULL);
CREATE TABLE IF NOT EXISTS geo_site_checks(
    project TEXT PRIMARY KEY, revision INTEGER NOT NULL, actor TEXT NOT NULL,
    state TEXT NOT NULL, payload BLOB
);
CREATE TABLE IF NOT EXISTS geo_draft_cases(
    project TEXT NOT NULL, run_id TEXT NOT NULL, question_id TEXT NOT NULL,
    case_id TEXT NOT NULL, PRIMARY KEY(project,run_id,question_id)
);
CREATE TABLE IF NOT EXISTS geo_drafts(
    project TEXT NOT NULL, run_id TEXT NOT NULL, question_id TEXT NOT NULL,
    actor TEXT NOT NULL, state TEXT NOT NULL, payload BLOB,
    PRIMARY KEY(project,run_id,question_id)
);
CREATE TABLE IF NOT EXISTS geo_brand(project TEXT PRIMARY KEY, revision INTEGER NOT NULL, payload BLOB NOT NULL);
CREATE TABLE IF NOT EXISTS geo_sampling(project TEXT PRIMARY KEY, revision INTEGER NOT NULL, payload BLOB NOT NULL);
CREATE TABLE IF NOT EXISTS geo_search_runs(
    project TEXT NOT NULL, run_id TEXT NOT NULL, actor TEXT NOT NULL, state TEXT NOT NULL,
    created_at INTEGER NOT NULL, payload BLOB NOT NULL, PRIMARY KEY(project,run_id)
);
CREATE TABLE IF NOT EXISTS geo_search_receipts(
    project TEXT NOT NULL, run_id TEXT NOT NULL, question_id TEXT NOT NULL, payload BLOB NOT NULL,
    PRIMARY KEY(project,run_id,question_id)
);
CREATE TABLE IF NOT EXISTS geo_search_reservations(
    project TEXT NOT NULL, run_id TEXT NOT NULL, budget_ref TEXT NOT NULL, calls INTEGER NOT NULL,
    PRIMARY KEY(project,run_id)
);
CREATE TABLE IF NOT EXISTS geo_search_reconciliations(
    project TEXT NOT NULL, run_id TEXT NOT NULL, question_id TEXT NOT NULL,
    evidence_sha256 TEXT NOT NULL, recorded_at INTEGER NOT NULL,
    PRIMARY KEY(project,run_id,question_id)
);
CREATE TABLE IF NOT EXISTS geo_observations(
    project TEXT NOT NULL, observation_id TEXT NOT NULL, source_ref TEXT NOT NULL,
    question_id TEXT NOT NULL, payload BLOB NOT NULL, actor TEXT NOT NULL,
    PRIMARY KEY(project, observation_id), UNIQUE(project, source_ref, question_id)
);
CREATE TABLE IF NOT EXISTS geo_commands(project TEXT NOT NULL, actor TEXT NOT NULL, request_id TEXT NOT NULL, digest TEXT NOT NULL, state TEXT NOT NULL, result BLOB, PRIMARY KEY(project,actor,request_id));
'''

def sampling_settings(data, profiles):
    fields = {'profile_id','language','market','question_set'}
    if type(data) is not dict or set(data) != fields:
        raise ValueError('GEO_SAMPLING_FIELDS')
    profile = data['profile_id']
    if profile is not None and identifier(profile) not in {p['id'] for p in profiles}:
        raise Denied('GEO_SAMPLING_PROFILE_NOT_ADMITTED')
    language = data['language']
    if type(language) is not str or not re.fullmatch(r'[A-Za-z]{2,8}(?:-[A-Za-z0-9]{1,8}){0,3}',language):
        raise ValueError('GEO_SAMPLING_LANGUAGE')
    safe_text(data['market'],100)
    if not data['market'].strip():
        raise ValueError('GEO_SAMPLING_MARKET')
    identifier(data['question_set'])
    return data

def comparison_scope(plan):
    execution = plan['execution_plan']
    brand_identity = ('name',plan['brand_name']) if 'brand_name' in plan else ('revision',plan['brand_revision'])
    return (brand_identity,plan['brand_website'],plan['settings'],plan['question_set_sha256'],
            execution['profile']['model'],execution['profile']['max_output_tokens'],
            execution['location'],execution['questions'],execution.get('search_policy'))


def citation_key(url):
    """Compare public page URLs without assuming aliases or redirects."""
    if not isinstance(url,str) or '\\' in url or any(ord(c)<=32 for c in url):
        return None
    try:
        parsed = urlsplit(url)
        if (parsed.scheme not in ('http','https') or not parsed.hostname
            or parsed.username is not None or parsed.password is not None):
            return None
        port = parsed.port if parsed.port is not None else (443 if parsed.scheme=='https' else 80)
        query = tuple((k,v) for k,v in parse_qsl(parsed.query,keep_blank_values=True)
                      if k.lower() not in ('utm_source','utm_medium','utm_campaign','utm_term','utm_content'))
        return parsed.hostname,parsed.scheme,port,parsed.path or '/',query
    except ValueError:
        return None

def answer_citations(receipt):
    for answer in receipt.get('answers',[]):
        if not (answer.get('text') or '').strip():
            continue
        for citation in answer.get('annotations',[]):
            if citation.get('type')=='url_citation':
                key = citation_key(citation.get('url'))
                if key:
                    yield key

def search_signal(receipt, host):
    answers = receipt.get('answers',[])
    if (receipt.get('provider_state')!='completed' or not receipt.get('model')
        or not any(call.get('status')=='completed' for call in receipt.get('search_calls',[]))
        or not any((part.get('text') or '').strip() for part in answers)):
        return 'SEARCH_EVIDENCE_INCOMPLETE'
    if host and any(key[0]==host for key in answer_citations(receipt)):
        return 'OFFICIAL_HOST_REVIEW'
    return 'NO_OFFICIAL_HOST_CITATION' if host else 'REGISTERED_HOST_UNAVAILABLE'

def public_release(data, now):
    fields = {'release_id','url','version_sha256','html_sha256','receipt_sha256','published_at','read_at'}
    if type(data) is not dict or set(data) != fields:
        raise ValueError('GEO_PUBLIC_RELEASE_FIELDS')
    identifier(data['release_id'])
    for name in ('version_sha256','html_sha256','receipt_sha256'):
        if type(data[name]) is not str or not re.fullmatch(r'[a-f0-9]{64}',data[name]):
            raise ValueError('GEO_PUBLIC_RELEASE_DIGEST')
    if any(type(data[k]) is not int for k in ('published_at','read_at')) or not 0<data['published_at']<=data['read_at']<=now:
        raise ValueError('GEO_PUBLIC_RELEASE_TIME')
    url = safe_text(data['url'],2000)
    parsed = urlsplit(url)
    if parsed.scheme!='https' or not parsed.hostname or parsed.username or parsed.password or parsed.fragment:
        raise ValueError('GEO_PUBLIC_RELEASE_URL')
    return data

def install(center, search_catalog=None):
    center.db.executescript(DDL)
    center.geo = Geo(center,search_catalog)
    return center.geo

def import_authority(center, document, key):
    """Same authority signing key/convention as original import-authority.
    No browser grant API. Per-project monotonic signed entitlement, never inferred
    from membership, email, UI plan text or fabricated provider responses.
    """
    if type(key) is not bytes or len(key) < 32 or type(document) is not dict or set(document) != {'payload', 'signature'}:
        raise Denied('GEO_AUTHORITY_REQUIRED')
    data = document['payload']
    if type(document['signature']) is not str or not hmac.compare_digest(hmac.new(key, canonical(data), hashlib.sha256).hexdigest(), document['signature']):
        raise Denied('GEO_AUTHORITY_SIGNATURE')
    fields = {'project_id', 'tenant_id', 'customer_id', 'revision', 'enabled', 'plan', 'valid_until', 'quota', 'remaining', 'source_ref'}
    optional = {'version_document_id','sampling_profiles','sampling_default','sampling_question_sets','public_release','draft_enabled','review_targets','site_check_url','question_set_labels'}
    if 'site_check_url' in data:
        from scripts.pr122_customer_geo_site import site_target
        site_target(safe_text(data['site_check_url'],2000))
    targets = data.get('review_targets',{})
    if type(targets) is not dict or len(targets)>100:
        raise ValueError('GEO_REVIEW_TARGETS')
    for public_url,target in targets.items():
        parsed = urlsplit(safe_text(public_url,2000))
        if (parsed.scheme!='https' or not parsed.hostname or parsed.username is not None
                or parsed.query or parsed.fragment or type(target) is not dict
                or set(target)!={'page','page_sha256'} or not isinstance(target['page'],str)
                or not re.fullmatch(r'/[A-Za-z0-9/_\-.]{1,300}',target['page']) or '..' in target['page']
                or not isinstance(target['page_sha256'],str) or not re.fullmatch('[a-f0-9]{64}',target['page_sha256'])):
            raise ValueError('GEO_REVIEW_TARGET')
    if type(data.get('draft_enabled',False)) is not bool:
        raise ValueError('GEO_DRAFT_PERMISSION')
    if type(data) is not dict or not fields <= set(data) <= fields|optional:
        raise ValueError('GEO_AUTHORITY_FIELDS')
    if 'version_document_id' in data:identifier(data['version_document_id'])
    if 'public_release' in data:
        if 'version_document_id' not in data:
            raise Denied('GEO_PUBLIC_RELEASE_VERSION_REQUIRED')
        public_release(data['public_release'],center.now())
    profiles = data.get('sampling_profiles', [])
    if type(profiles) is not list or len(profiles) > 20:
        raise ValueError('GEO_SAMPLING_PROFILES')
    profile_ids = set()
    for profile in profiles:
        if type(profile) is not dict or set(profile) != {'id','label'}:
            raise ValueError('GEO_SAMPLING_PROFILE')
        profile_id = identifier(profile['id'])
        safe_text(profile['label'], 120)
        if not profile['label'].strip() or profile_id in profile_ids:
            raise ValueError('GEO_SAMPLING_PROFILE')
        profile_ids.add(profile_id)
    if 'sampling_default' in data:
        sampling_settings(data['sampling_default'],profiles)
    question_sets = data.get('sampling_question_sets', {})
    labels = data.get('question_set_labels',{})
    if type(labels) is not dict or type(question_sets) is not dict or not labels.keys()<=question_sets.keys():
        raise ValueError('GEO_QUESTION_SET_LABELS')
    for label in labels.values():
        if not safe_text(label,120).strip():
            raise ValueError('GEO_QUESTION_SET_LABELS')
    if type(question_sets) is not dict or len(question_sets)>50:
        raise ValueError('GEO_QUESTION_SET_REGISTRY')
    for question_set, sha256 in question_sets.items():
        identifier(question_set)
        if type(sha256) is not str or not re.fullmatch(r'[a-f0-9]{64}',sha256):
            raise ValueError('GEO_QUESTION_SET_DIGEST')
    for k in ('project_id', 'tenant_id', 'customer_id', 'source_ref'):
        identifier(data[k])
    if type(data['revision']) is not int or data['revision'] < 1 or type(data['enabled']) is not bool:
        raise ValueError('GEO_AUTHORITY_REVISION')
    if type(data['valid_until']) is not int or data['valid_until'] <= center.now():
        raise Denied('GEO_AUTHORITY_EXPIRED')
    safe_text(data['plan'], 150)
    if any(type(data[k]) is not int or data[k] < 0 for k in ('quota', 'remaining')) or data['remaining'] > data['quota']:
        raise ValueError('GEO_QUOTA')
    with center.tx():
        p = center.db.execute('SELECT * FROM projects WHERE id=? AND active=1', (data['project_id'],)).fetchone()
        if not p or p['expires'] <= center.now() or (p['tenant'], p['customer']) != (data['tenant_id'], data['customer_id']):
            raise Denied('GEO_AUTHORITY_SUBJECT')
        old = center.db.execute('SELECT revision FROM geo_authority WHERE project=?', (p['id'],)).fetchone()
        if old and old[0] >= data['revision']:
            raise Conflict('GEO_AUTHORITY_REPLAY')
        center.db.execute('INSERT OR REPLACE INTO geo_authority VALUES(?,?,?)', (p['id'], data['revision'], center.encrypt(canonical(data), 'geo-authority:'+p['id'])))
        center.audit(p['id'], 'authority', 'GEO_AUTHORITY_SYNC', str(data['revision']))
    return {'project_id': data['project_id'], 'revision': data['revision']}

class Geo:
    def __init__(self, center, search_catalog=None):
        self.c = center
        self.search_catalog = search_catalog
        self.trial = None

    def bind_trial(self, record):
        # This is an internal self-operated workspace, never a CRM order or contract.
        # A new owner cannot inherit another owner's observations or command receipts.
        suffix=hashlib.sha256(('xuanjunai.xin/geo/'+record['owner_id']).encode()).hexdigest()[:24]
        self.trial={**record,'project_id':'geo-site-'+suffix,
                    'tenant_id':'xuanjunai-internal','customer_id':'xuanjunai-site'}

    def subject(self, uid, body, write=False):
        if self.trial is not None:
            scope=self.trial
            if (not scope['enabled'] or uid!=scope['owner_id'] or body.get('project_id')!=scope['project_id']
                    or body.get('tenant_id')!=scope['tenant_id']
                    or body.get('customer_id',scope['customer_id'])!=scope['customer_id']
                    or not self.c.db.execute('SELECT 1 FROM accounts WHERE id=? AND verified=1',(uid,)).fetchone()
                    or self.c.db.execute('SELECT 1 FROM projects WHERE id=?',(scope['project_id'],)).fetchone()):
                raise Denied('GEO_TRIAL_SUBJECT')
            return {'id':scope['project_id'],'tenant':scope['tenant_id'],
                    'customer':scope['customer_id'],'owner':uid},'OWNER'
        p, role, _ = self.c.project(uid, body['project_id'], ('OWNER', 'EDITOR') if write else ('OWNER', 'EDITOR', 'VIEWER'))
        if p['tenant'] != body['tenant_id'] or ('customer_id' in body and body['customer_id'] != p['customer']):
            raise Denied('GEO_SUBJECT_MISMATCH')
        return p, role

    def entitlement(self, p):
        row = self.c.db.execute('SELECT payload FROM geo_authority WHERE project=?', (p['id'],)).fetchone()
        missing = {'enabled':False, 'plan':None, 'valid_until':None, 'quota':None, 'remaining':None, 'source_ref':None}
        if self.trial is not None:
            # Trial enrollment does not issue, replace or revive commercial grants.
            scope=self.trial
            if (not scope['enabled'] or row or (p['id'],p['tenant'],p['customer'],p['owner'])!=(
                    scope['project_id'],scope['tenant_id'],scope['customer_id'],scope['owner_id'])):
                return missing
            return {**missing,'enabled':True,'plan':'官网首案试用','quota':0,'remaining':0,
                    'sampling_profiles':[],'sampling_default':None,'sampling_question_sets':{},
                    'question_set_labels':{},'draft_enabled':False,'site_check_url':'https://xuanjunai.xin/',
                    'review_targets':{},'public_release':None}
        if not row:
            return missing
        data = json.loads(self.c.decrypt(row[0], 'geo-authority:'+p['id']))
        if (data['tenant_id'],data['customer_id']) != (p['tenant'],p['customer']):
            raise Denied('GEO_AUTHORITY_SUBJECT')
        enabled = data['enabled'] and data['valid_until'] > self.c.now()
        return {**{k:data[k] for k in missing}, 'enabled':enabled,
                'sampling_profiles':data.get('sampling_profiles', []) if enabled else [],
                'sampling_default':data.get('sampling_default') if enabled else None,
                'sampling_question_sets':data.get('sampling_question_sets', {}) if enabled else {},
                'question_set_labels':data.get('question_set_labels',{}) if enabled else {},
                'draft_enabled':enabled and data.get('draft_enabled',False),
                'site_check_url':data.get('site_check_url') if enabled else None,
                'review_targets':data.get('review_targets') if enabled else None,
                'public_release':data.get('public_release') if enabled else None}

    def sampling(self, project, profiles):
        row = self.c.db.execute('SELECT revision,payload FROM geo_sampling WHERE project=?',
                                (project['id'],)).fetchone()
        if not row:
            return {'revision':0, 'settings':None, 'profiles':profiles,
                    'execution_status':'NOT_CONNECTED'}
        settings = json.loads(self.c.decrypt(row['payload'], 'geo-sampling:'+project['id']))
        active = {p['id'] for p in profiles}
        return {'revision':row['revision'], 'settings':settings, 'profiles':profiles,
                'execution_status':'PROFILE_RETIRED' if settings['profile_id'] not in active|{None}
                else 'NOT_CONNECTED'}

    def save_sampling(self, project, form, profiles):
        fields = {'expected_revision','profile_id','language','market','question_set'}
        if type(form) is not dict or set(form) != fields:
            raise ValueError('GEO_SAMPLING_FIELDS')
        if type(form['expected_revision']) is not int or form['expected_revision'] < 0:
            raise ValueError('GEO_SAMPLING_REVISION')
        settings = sampling_settings({k:form[k] for k in fields-{'expected_revision'}},profiles)
        current = self.sampling(project,profiles)['revision']
        if form['expected_revision'] != current:
            raise Conflict('GEO_SAMPLING_REVISION_CONFLICT')
        revision = current+1
        payload = self.c.encrypt(canonical(settings), 'geo-sampling:'+project['id'])
        self.c.db.execute('INSERT OR REPLACE INTO geo_sampling VALUES(?,?,?)',
                          (project['id'],revision,payload))
        return revision

    def plan_search(self, project, brand, sampling, entitlement, settings):
        if self.search_catalog is None:
            raise Unavailable('SEARCH_EXECUTOR_NOT_CONNECTED')
        digest = entitlement['sampling_question_sets'][settings['question_set']]
        # Only a protected execution adapter can supply a verified question set,
        # authorized executor identity and budget reference. This call queues no work.
        plan = self.search_catalog.freeze(
            project_id=project['id'], tenant_id=project['tenant'], profile_id=settings['profile_id'],
            question_set=settings['question_set'], question_set_sha256=digest,
            language=settings['language'], market=settings['market'], brand_website=brand['website'],
            brand_name=brand['name'])
        return {'brand_revision':brand['revision'],'brand_name':brand['name'],'brand_website':brand['website'],
                'sampling_revision':sampling['revision'],'settings':settings,
                'question_set_sha256':digest,'execution_plan':plan}

    def latest_search(self, project_id, *, current_brand=None):
        row = self.c.db.execute(
            'SELECT run_id,state,created_at,payload FROM geo_search_runs WHERE project=? ORDER BY rowid DESC LIMIT 1',
            (project_id,)).fetchone()
        if not row:
            return None
        receipts = self.c.db.execute(
            'SELECT question_id FROM geo_search_receipts WHERE project=? AND run_id=? ORDER BY rowid',
            (project_id,row['run_id'])).fetchall()
        run_id = row['run_id']
        plan = json.loads(self.c.decrypt(row['payload'],'geo-search-run:'+project_id+':'+run_id))
        if current_brand is not None and row['state'] not in ('QUEUED','RUNNING','UNKNOWN'):
            if (plan.get('brand_name'),plan['brand_website']) != (current_brand['name'],current_brand['website']):
                return None
        planned_ids = [question['id'] for question in plan['execution_plan']['questions']]
        received_ids = [receipt['question_id'] for receipt in receipts]
        skipped_ids = {item['question_id'] for item in self.c.db.execute(
            'SELECT question_id FROM geo_search_reconciliations WHERE project=? AND run_id=?',(project_id,run_id))}
        return {'run_id':run_id,'state':row['state'],'created_at':row['created_at'],
                'planned_questions':len(planned_ids), 'receipts':len(receipts),'question_ids':received_ids,
                'reconciliation_question_id':next((qid for qid in planned_ids if qid not in received_ids and qid not in skipped_ids),None)
                if row['state']=='UNKNOWN' else None}

    def brand(self, project):
        row = self.c.db.execute('SELECT revision,payload FROM geo_brand WHERE project=?',
                                (project['id'],)).fetchone()
        if not row:
            return None
        return {**json.loads(self.c.decrypt(row['payload'],'geo-brand:'+project['id'])),
                'status':'READY','revision':row['revision']}

    def search_readiness(self, project, brand, sampling, entitlement):
        settings = sampling['settings'] or entitlement['sampling_default']
        digest = entitlement['sampling_question_sets'].get(settings['question_set']) if settings else None
        latest = self.latest_search(project['id'],current_brand=brand)
        plan, requested = None, None
        if latest and latest['state']=='UNKNOWN':
            reason = 'GEO_SEARCH_RUN_OUTCOME_UNKNOWN'
        elif latest and latest['state'] in ('QUEUED','RUNNING'):
            reason = 'GEO_SEARCH_RUN_ACTIVE'
        elif not brand or not brand.get('website'):
            reason = 'BRAND_WEBSITE_REQUIRED'
        elif settings is None:
            reason = 'SAMPLING_SCOPE_REQUIRED'
        elif sampling['execution_status']=='PROFILE_RETIRED':
            reason = 'SAMPLING_PROFILE_RETIRED'
        elif settings['profile_id'] is None:
            reason = 'SEARCH_PROFILE_REQUIRED'
        elif digest is None:
            reason = 'QUESTION_SET_NOT_REGISTERED'
        elif entitlement['remaining']==0:
            reason = 'GEO_QUOTA_EXHAUSTED'
        elif self.search_catalog is None:
            reason = 'SEARCH_EXECUTOR_NOT_CONNECTED'
        else:
            try:
                plan = self.plan_search(project,brand,sampling,entitlement,settings)
                requested = self.search_catalog.check_budget(self.c,project,plan['execution_plan'],entitlement)
                reason = None
            except (Denied,Unavailable,ValueError) as error:
                reason = str(error) if str(error).startswith('GEO_') else 'GEO_SEARCH_RUNTIME_SCOPE'
        return {'status':'BLOCKED' if reason else 'READY','reason':reason,
                'question_set_sha256':digest,'requested_calls':requested},latest,plan

    def queue_search(self, uid, project, entitlement, form):
        if self.search_catalog is None:
            raise Unavailable('SEARCH_EXECUTOR_NOT_CONNECTED')
        if type(form) is not dict or set(form) != {'brand_revision','sampling_revision'}:
            raise ValueError('GEO_SEARCH_REVISION_FIELDS')
        if any(type(form[k]) is not int for k in form):
            raise ValueError('GEO_SEARCH_REVISION_FIELDS')
        brand = self.brand(project)
        sampling = self.sampling(project,entitlement['sampling_profiles'])
        readiness, _, plan = self.search_readiness(project,brand,sampling,entitlement)
        if readiness['status']!='READY':
            raise Unavailable(readiness['reason'])
        if (form['brand_revision'],form['sampling_revision']) != (brand['revision'],sampling['revision']):
            raise Conflict('GEO_SEARCH_SCOPE_CHANGED')
        run_id = 'geo_'+secrets.token_hex(16)
        self.search_catalog.reserve(self.c,project,run_id,plan['execution_plan'],entitlement)
        payload = self.c.encrypt(canonical(plan),'geo-search-run:'+project['id']+':'+run_id)
        self.c.db.execute('INSERT INTO geo_search_runs VALUES(?,?,?,?,?,?)',
                          (project['id'],run_id,uid,'QUEUED',self.c.now(),payload))
        return run_id

    def optimization_review(self, project_id, brand, run, entitlement):
        if not brand or run['state'] not in ('COMPLETED','PARTIAL'):
            return [],None
        run_id = run['run_id']
        payload = self.c.db.execute(
            'SELECT payload FROM geo_search_runs WHERE project=? AND run_id=?',
            (project_id,run_id)).fetchone()[0]
        plan = json.loads(self.c.decrypt(payload,'geo-search-run:'+project_id+':'+run_id))
        if plan.get('brand_name')!=brand['name'] or plan['brand_website']!=brand['website']:
            return [],None
        host = urlsplit(brand['website']).hostname
        current_digest = entitlement['sampling_question_sets'].get(plan['settings']['question_set'])
        facts = {q['id']:q['public_fact'] for q in plan['execution_plan']['questions']
                 if 'public_fact' in q and current_digest==plan['question_set_sha256']}
        drafts = {row['question_id']:row for row in self.c.db.execute(
            'SELECT question_id,state,payload FROM geo_drafts WHERE project=? AND run_id=?',(project_id,run_id))}
        targets = self.review_targets(entitlement,plan['execution_plan'])
        cases = {row['question_id']:row['case_id'] for row in self.c.db.execute(
            'SELECT question_id,case_id FROM geo_draft_cases WHERE project=? AND run_id=?',(project_id,run_id))}
        items = []
        for row in self.c.db.execute(
                'SELECT question_id,payload FROM geo_search_receipts WHERE project=? AND run_id=? ORDER BY rowid',
                (project_id,run_id)):
            qid = row['question_id']
            aad = 'geo-search-receipt:'+project_id+':'+run_id+':'+qid
            receipt = json.loads(self.c.decrypt(row['payload'],aad))
            signal = search_signal(receipt,host)
            if signal in ('OFFICIAL_HOST_REVIEW','NO_OFFICIAL_HOST_CITATION'):
                item = {'question_id':qid,'question':receipt['question'],'source_review':signal}
                name = brand['name'].strip().casefold()
                if name and name not in receipt['question'].casefold():
                    item['unprompted_mention'] = any(
                        name in (part.get('text') or '').casefold() for part in receipt['answers'])
                if qid in facts:
                    item['public_fact'] = facts[qid]
                    item['target_cited'] = citation_key(facts[qid]['url']) in answer_citations(receipt)
                    if entitlement['draft_enabled'] and qid in drafts:
                        draft = drafts[qid]
                        item['draft_state'] = draft['state']
                        if draft['state']=='READY':
                            aad = 'geo-draft:'+project_id+':'+run_id+':'+qid
                            item['draft_text'] = json.loads(self.c.decrypt(draft['payload'],aad))['text']
                            item['draft_sha256'] = hashlib.sha256(item['draft_text'].encode()).hexdigest()
                            item['review_target_available'] = qid in targets
                            if qid in targets:
                                item['review_target_sha256'] = hashlib.sha256(canonical(targets[qid])).hexdigest()
                            if qid in cases:
                                item['case_id'] = cases[qid]
                items.append(item)
        return items,plan['execution_plan']

    @staticmethod
    def review_targets(entitlement, execution):
        # An explicit empty mapping revokes even legacy question-level targets.
        mapping = entitlement.get('review_targets')
        if mapping is None:
            return {q['id']:q['review_target'] for q in execution['questions'] if 'review_target' in q}
        return {q['id']:mapping[q['public_fact']['url']] for q in execution['questions']
                if 'public_fact' in q and q['public_fact']['url'] in mapping}

    def draft_source(self, project, entitlement, run_id, qid, *, for_review=False):
        if not entitlement.get('draft_enabled'):
            raise Denied('GEO_DRAFT_UNAVAILABLE')
        latest = self.latest_search(project['id'])
        if not latest or latest['run_id']!=run_id:
            raise Conflict('GEO_DRAFT_RUN_CHANGED')
        items,execution = self.optimization_review(project['id'],self.brand(project),latest,entitlement)
        source = next((item for item in items if item['question_id']==qid and 'public_fact' in item),None)
        if source is None:
            raise Denied('GEO_DRAFT_FACT_REQUIRED')
        if not for_review:
            self.check_draft_profile(entitlement,execution)
        return source,execution

    def check_draft_profile(self, entitlement, execution):
        if not self.search_catalog:
            raise Denied('GEO_DRAFT_UNAVAILABLE')
        if not entitlement['remaining']:
            raise Denied('GEO_SEARCH_BUDGET_EXHAUSTED')
        if (execution['profile_id'] not in {p['id'] for p in entitlement['sampling_profiles']}
                or self.search_catalog.profile(execution['profile_id'])!=execution['profile']):
            raise Denied('GEO_DRAFT_PROFILE_CHANGED')

    def submit_draft(self, uid, project, entitlement, form):
        from scripts.pr122_customer_changes import Changes
        self.c.project(uid,project['id'],{'OWNER'})
        if not entitlement.get('draft_enabled'):
            raise Unavailable('GEO_DRAFT_UNAVAILABLE')
        if type(form) is not dict or set(form)!={'run_id','question_id','draft_sha256','review_target_sha256'}:
            raise ValueError('GEO_DRAFT_REVIEW_FIELDS')
        run_id,qid = identifier(form['run_id']),identifier(form['question_id'])
        item,execution = self.draft_source(project,entitlement,run_id,qid,for_review=True)
        if (item.get('draft_state')!='READY' or item['draft_sha256']!=form['draft_sha256']
                or not item['review_target_available'] or 'case_id' in item):
            raise Conflict('GEO_DRAFT_REVIEW_CHANGED')
        if form['review_target_sha256']!=item['review_target_sha256']:
            raise Conflict('GEO_DRAFT_REVIEW_CHANGED')
        target = self.review_targets(entitlement,execution)[qid]
        case = Changes(self.c).submit(uid,project['id'],target['page'],target['page_sha256'],item['draft_text'])
        self.c.db.execute('INSERT INTO geo_draft_cases VALUES(?,?,?,?)',(project['id'],run_id,qid,case['id']))
        return {'method':'DRAFT_REVIEW','case_id':case['id'],'review_state':case['state']}

    def queue_draft(self, uid, project, entitlement, form):
        if not entitlement.get('draft_enabled') or self.search_catalog is None:
            raise Unavailable('GEO_DRAFT_UNAVAILABLE')
        if type(form) is not dict or set(form)!={'run_id','question_id'}:
            raise ValueError('GEO_DRAFT_FIELDS')
        run_id,qid = identifier(form['run_id']),identifier(form['question_id'])
        source,execution = self.draft_source(project,entitlement,run_id,qid)
        if 'draft_state' in source:
            raise Conflict('GEO_DRAFT_EXISTS')
        self.search_catalog.reserve(self.c,project,'draft_'+secrets.token_hex(16),
                                    {**execution,'questions':[source]},entitlement)
        self.c.db.execute("INSERT INTO geo_drafts VALUES(?,?,?,?,'QUEUED',NULL)",
                          (project['id'],run_id,qid,uid))
        return {'method':'DRAFT','run_id':run_id,'question_id':qid}

    def snapshot(self, uid, body):
        if type(body) is not dict or set(body) != {'project_id','tenant_id','customer_id'}:
            raise ValueError('GEO_SNAPSHOT_FIELDS')
        with self.c.tx():
            p, role = self.subject(uid, body)
            ent = self.entitlement(p)
            actions = {k:False for k in ACTIONS}
            actions['SAVE_BRAND'] = ent['enabled'] and role in ('OWNER','EDITOR')
            actions['IMPORT_OBSERVATION'] = actions['SAVE_BRAND']
            actions['SAVE_SAMPLING'] = actions['SAVE_BRAND'] and self.trial is None
            result = {'tenant_id':p['tenant'], 'project_id':p['id'], 'customer_id':p['customer'], 'connection':'CONNECTED',
                      'entitlement':{k:ent[k] for k in ('enabled','plan','valid_until','quota','remaining','source_ref')}, 'actions':actions,
                      'approval_required':False, 'approval_state':'UNKNOWN'}
            if ent['enabled']:
                result['sampling'] = self.sampling(p, ent['sampling_profiles'])
                result['sampling']['suggested_settings'] = ent['sampling_default']
                result['sampling']['question_sets'] = [
                    {'id':key,'label':ent['question_set_labels'].get(key,key)}
                    for key in ent['sampling_question_sets']]
                result['usage'] = {'status':'READY', 'plan':ent['plan'], 'quota':ent['quota'], 'remaining':ent['remaining'], 'used':ent['quota']-ent['remaining'], 'valid_until':ent['valid_until'], 'source':ent['source_ref']}
            if ent['enabled']:
                brand = self.brand(p)
                if not brand and actions['SAVE_BRAND'] and ent.get('site_check_url'):
                    result['suggested_website'] = ent['site_check_url']
                if brand:
                    result['brand'] = brand
                    if (self.trial is not None and brand['name']=='玄钧AI新'
                            and brand['website'].rstrip('/')=='https://xuanjunai.xin'):
                        from scripts.pr122_customer_geo_public import load_trial
                        public_search=load_trial(self.c)
                        if public_search:
                            result['public_search']=public_search
                    if ent.get('site_check_url') and ent['site_check_url'].rstrip('/')==brand['website'].rstrip('/'):
                        check = self.c.db.execute('SELECT state,payload FROM geo_site_checks WHERE project=? AND revision=?',
                                                  (p['id'],brand['revision'])).fetchone()
                        if check:
                            result['site_check'] = {'state':check['state']}
                            if check['payload']:
                                result['site_check'].update(json.loads(self.c.decrypt(check['payload'],'geo-site:'+p['id'])))
                readiness,latest,plan = self.search_readiness(p,brand,result['sampling'],ent)
                if self.trial is not None:
                    readiness={'status':'BLOCKED','reason':'TRIAL_SITE_AND_MANUAL_ONLY'}
                    latest=None
                result['diagnosis_start'] = readiness
                if readiness['status']=='READY':
                    result['sampling']['execution_status']='READY'
                    if actions['SAVE_BRAND']:
                        readiness['questions'] = [q['prompt'] for q in plan['execution_plan']['questions']]
                if latest:
                    result['diagnosis_run'] = latest
                    reviews,execution = self.optimization_review(p['id'],brand,latest,ent)
                    result['optimization_review'] = reviews
                    if reviews:
                        unprompted = [item for item in reviews if 'unprompted_mention' in item]
                        targeted = [item for item in reviews if 'target_cited' in item]
                        result['metrics'] = {
                            'status':'READY',
                            'target_page':{'numerator':sum(item['target_cited'] for item in targeted),
                                           'denominator':len(targeted)},
                            'official_link':{
                                'numerator':sum(item['source_review']=='OFFICIAL_HOST_REVIEW' for item in reviews),
                                'denominator':len(reviews)},
                            'unprompted_mention':{
                                'numerator':sum(item['unprompted_mention'] for item in unprompted),
                                'denominator':len(unprompted)},
                            'valid_answers':{'value':len(reviews)},
                            'planned_questions':latest['planned_questions']}
                    actions['SUBMIT_DRAFT'] = role=='OWNER' and any(
                        item.get('review_target_available') and 'case_id' not in item
                        for item in result['optimization_review'])
                    candidate = next((item for item in reviews if 'public_fact' in item
                                      and 'draft_state' not in item),None)
                    if candidate and actions['SAVE_BRAND'] and ent['draft_enabled']:
                        try:
                            self.check_draft_profile(ent,execution)
                            self.search_catalog.check_budget(self.c,p,{**execution,'questions':[candidate]},ent)
                            actions['GENERATE_DRAFT'] = True
                        except (Denied,Unavailable) as error:
                            result['draft_blocked'] = ('BUDGET' if str(error)=='GEO_SEARCH_BUDGET_EXHAUSTED'
                                                       else 'PROFILE')
                actions['REFRESH_DIAGNOSIS'] = readiness['status']=='READY' and actions['SAVE_BRAND']
            # Missing real sampling/version/usage providers stay missing, not mock READY.
            for domain in ('diagnosis','task','versions','results','next_round','billing_usage'):
                result[domain] = {'status':'NOT_CONNECTED'}
            if ent['enabled']:
                from scripts.pr122_customer_geo_versions import accepted_version
                if self.trial is None:
                    result['versions'] = accepted_version(self.c,p)
                release = self.bound_public_release(ent,result.get('brand'),result['versions'])
                if release:
                    result['versions']['publication_status'] = 'PUBLISHED'
                    result['versions']['public_release'] = release
                if role in ('OWNER', 'EDITOR'):
                    count = self.c.db.execute(
                        'SELECT COUNT(*) FROM geo_observations WHERE project=?', (p['id'],)
                    ).fetchone()[0]
                    result['manual_evidence'] = {'status':'READY', 'count':count}
            row = self.c.db.execute('SELECT request_id,state,result FROM geo_commands WHERE project=? AND actor=? ORDER BY rowid DESC LIMIT 1', (p['id'],uid)).fetchone()
            result['last_command'] = self.command_receipt(p['id'], uid, row) if row else None
            return result

    def command_receipt(self, project_id, uid, row):
        receipt = {'request_id':row['request_id'], 'state':row['state']}
        if row['state'] == 'SUCCEEDED':
            key = 'geo-command:'+project_id+':'+uid+':'+row['request_id']
            result = json.loads(self.c.decrypt(row['result'], key))
            if result.get('method') == 'MANUAL':
                receipt.update(method='MANUAL', observation_id=result['observation_id'])
            elif result.get('method') == 'SAMPLING':
                receipt.update(method='SAMPLING', revision=result['revision'])
            elif result.get('method') == 'SEARCH_RUN':
                receipt.update(method='SEARCH_RUN',run_id=result['run_id'])
        return receipt

    def command_status(self, uid, body):
        if type(body) is not dict or set(body) != {'project_id', 'tenant_id', 'customer_id', 'request_id'}:
            raise ValueError('GEO_COMMAND_STATUS_FIELDS')
        request_id = identifier(body['request_id'])
        with self.c.tx():
            project, _ = self.subject(uid, body)
            row = self.c.db.execute(
                'SELECT request_id,state,result FROM geo_commands WHERE project=? AND actor=? AND request_id=?',
                (project['id'], uid, request_id),
            ).fetchone()
            return self.command_receipt(project['id'], uid, row) if row else {'request_id':request_id, 'state':'NOT_RECORDED'}

    def search_receipt(self, uid, body):
        if type(body) is not dict or set(body) != {'project_id','tenant_id','customer_id','run_id','question_id'}:
            raise ValueError('GEO_SEARCH_READ_FIELDS')
        run_id, question_id = identifier(body['run_id']), identifier(body['question_id'])
        with self.c.tx():
            p, _ = self.subject(uid,body)
            if not self.entitlement(p)['enabled']:
                raise Denied('GEO_ENTITLEMENT_REQUIRED')
            row = self.c.db.execute(
                '''SELECT evidence.payload,run.payload AS run_payload
                   FROM geo_search_receipts AS evidence
                   JOIN geo_search_runs AS run ON run.project=evidence.project AND run.run_id=evidence.run_id
                   WHERE evidence.project=? AND evidence.run_id=? AND evidence.question_id=?''',
                (p['id'],run_id,question_id)).fetchone()
            if not row:
                return 404, {'error':'GEO_SEARCH_RECEIPT_NOT_FOUND'}
            aad = 'geo-search-receipt:'+p['id']+':'+run_id+':'+question_id
            evidence = json.loads(self.c.decrypt(row['payload'],aad))
            run = json.loads(self.c.decrypt(row['run_payload'],'geo-search-run:'+p['id']+':'+run_id))
            try:
                host = urlsplit(run['brand_website']).hostname
            except ValueError:
                host = None
            return 200, {'run_id':run_id,'question_id':question_id,
                         'receipt':{**evidence,'source_review':search_signal(evidence,host)}}

    def bound_public_release(self, entitlement, brand, accepted):
        release = entitlement.get('public_release')
        if not release or not brand or not brand.get('website') or accepted.get('status')!='READY':
            return None
        if accepted['source']['version_sha256']!=release['version_sha256']:
            return None
        try:
            return release if urlsplit(brand['website']).hostname==urlsplit(release['url']).hostname else None
        except ValueError:
            return None

    def previous_matching_run(self, project_id, after_id):
        rows = self.c.db.execute(
            """SELECT run_id,state,payload FROM geo_search_runs WHERE project=? AND rowid<=(
                SELECT rowid FROM geo_search_runs WHERE project=? AND run_id=?
            ) AND state IN ('COMPLETED','PARTIAL') ORDER BY rowid DESC""",
            (project_id,project_id,after_id))
        expected = None
        for row in rows:
            if expected is None and row['run_id']!=after_id:
                break
            aad = 'geo-search-run:'+project_id+':'+row['run_id']
            scope = comparison_scope(json.loads(self.c.decrypt(row['payload'],aad)))
            if expected is None:
                expected = scope
            elif scope==expected:
                return row['run_id']
        return None

    def compare_search(self, uid, body):
        fields = {'project_id','tenant_id','customer_id','before_run_id','after_run_id'}
        if type(body) is not dict or set(body) != fields:
            raise ValueError('GEO_SEARCH_COMPARE_FIELDS')
        after_id = identifier(body['after_run_id'])
        before_id = identifier(body['before_run_id']) if body['before_run_id'] is not None else None
        with self.c.tx():
            project, _ = self.subject(uid,body)
            entitlement = self.entitlement(project)
            if not entitlement['enabled']:
                raise Denied('GEO_ENTITLEMENT_REQUIRED')
            if before_id is None:
                before_id = self.previous_matching_run(project['id'],after_id)
                if before_id is None:
                    return 200, {'status':'NO_BASELINE','before_run_id':None,'after_run_id':after_id}
            ids = [before_id,after_id]
            rows = [self.c.db.execute(
                'SELECT rowid,state,payload FROM geo_search_runs WHERE project=? AND run_id=?',
                (project['id'],run_id)).fetchone() for run_id in ids]
            if any(row is None for row in rows):
                return 404, {'error':'GEO_SEARCH_RUN_NOT_FOUND'}
            if rows[0]['rowid']>=rows[1]['rowid']:
                raise ValueError('GEO_SEARCH_COMPARE_ORDER')
            if any(row['state'] not in ('COMPLETED','PARTIAL') for row in rows):
                raise Conflict('GEO_SEARCH_COMPARE_INCOMPLETE')
            plans = [json.loads(self.c.decrypt(row['payload'],'geo-search-run:'+project['id']+':'+run_id))
                     for row,run_id in zip(rows,ids)]
            if comparison_scope(plans[0])!=comparison_scope(plans[1]):
                raise Conflict('GEO_SEARCH_COMPARE_SCOPE_CHANGED')
            try:
                host = urlsplit(plans[0]['brand_website']).hostname
            except ValueError:
                host = None
            if not host:
                raise Conflict('GEO_SEARCH_COMPARE_WEBSITE_REQUIRED')
            targets = {q['id']:citation_key(q['public_fact']['url'])
                       for q in plans[0]['execution_plan']['questions'] if 'public_fact' in q}
            def read(run_id):
                result = {}
                for row in self.c.db.execute(
                    'SELECT question_id,payload FROM geo_search_receipts WHERE project=? AND run_id=?',
                    (project['id'],run_id)):
                    qid = row['question_id']
                    aad = 'geo-search-receipt:'+project['id']+':'+run_id+':'+qid
                    item = json.loads(self.c.decrypt(row['payload'],aad))
                    signal = search_signal(item,host)
                    if signal=='SEARCH_EVIDENCE_INCOMPLETE':
                        continue
                    result[qid] = (item['model'],signal=='OFFICIAL_HOST_REVIEW',
                                   item.get('requested_at'),item.get('received_at'),
                                   targets.get(qid) in answer_citations(item))
                return result
            before,after = [read(run_id) for run_id in ids]
            questions = [q['id'] for q in plans[0]['execution_plan']['questions']]
            paired = [qid for qid in questions if qid in before and qid in after and before[qid][0]==after[qid][0]]
            targeted = [qid for qid in paired if targets.get(qid)]
            from scripts.pr122_customer_geo_versions import accepted_version
            release = self.bound_public_release(entitlement,{'website':plans[0]['brand_website']},
                                                accepted_version(self.c,project))
            # Queue time cannot establish when the provider actually searched.
            released_between = bool(release and paired and all(
                type(before[qid][3]) is int and before[qid][3]<release['published_at']
                and type(after[qid][2]) is int and release['read_at']<=after[qid][2]
                for qid in paired))
            return 200, {'before_run_id':ids[0],'after_run_id':ids[1],
                         'status':'READY' if paired else 'INSUFFICIENT',
                         'planned_questions':len(questions),'paired_questions':len(paired),
                         'paired_question_ids':paired,
                         'targeted_questions':len(targeted),
                         'before_target_page':sum(before[qid][4] for qid in targeted),
                         'after_target_page':sum(after[qid][4] for qid in targeted),
                         'before_same_host':sum(before[qid][1] for qid in paired),
                         'after_same_host':sum(after[qid][1] for qid in paired),
                         'public_release':release if released_between else None}

    def import_observation(self, uid, project, form):
        fields = {'question_id', 'question', 'question_set', 'entry_point', 'model', 'language',
                  'region', 'online', 'source_ref', 'observed_at', 'evidence_sha256',
                  'status', 'answer', 'citations'}
        if type(form) is not dict or set(form) != fields:
            raise ValueError('GEO_OBSERVATION_FIELDS')
        for field, limit in (('question',2000), ('question_set',128), ('entry_point',128),
                             ('model',128), ('language',35), ('region',100)):
            if type(form[field]) is not str or not form[field].strip():
                raise ValueError('GEO_OBSERVATION_TEXT')
            safe_text(form[field],limit)
        question_id, source_ref = identifier(form['question_id']), identifier(form['source_ref'])
        if form['online'] is not None and type(form['online']) is not bool:
            raise ValueError('GEO_OBSERVATION_ONLINE_STATE')
        if form['status'] not in ('ANSWERED','FAILED'):
            raise ValueError('GEO_OBSERVATION_STATE')
        if type(form['evidence_sha256']) is not str or not re.fullmatch(r'[a-f0-9]{64}', form['evidence_sha256']):
            raise ValueError('GEO_OBSERVATION_SHA256')
        observed_at = form['observed_at']
        if type(observed_at) is not str or not re.fullmatch(
                r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ', observed_at):
            raise ValueError('GEO_OBSERVATION_TIME')
        observed = datetime.strptime(observed_at, '%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=timezone.utc)
        if observed.timestamp() > self.c.now():
            raise ValueError('GEO_OBSERVATION_TIME')
        answer, citations = form['answer'], form['citations']
        if type(answer) is not str or len(answer)>24000 or type(citations) is not list or len(citations)>40:
            raise ValueError('GEO_OBSERVATION_ANSWER')
        if form['status']=='ANSWERED' and not answer.strip():
            raise ValueError('GEO_OBSERVATION_ANSWER_REQUIRED')
        if form['status']=='FAILED' and (answer or citations):
            raise ValueError('GEO_FAILED_OBSERVATION_ANSWER')
        for citation in citations:
            if type(citation) is not str or not 0<len(citation)<=2000 or re.search(r'[\s\\]',citation):
                raise ValueError('GEO_OBSERVATION_CITATION')
            if not citation_key(citation):
                raise ValueError('GEO_OBSERVATION_CITATION')
        if len(set(citations))!=len(citations):
            raise ValueError('GEO_DUPLICATE_CITATION')
        seed = [project['id'], source_ref, question_id]
        observation_id = hashlib.sha256(canonical(seed)).hexdigest()
        brand = self.brand(project)
        scope = {k:brand[k] for k in ('name','website','revision')} if brand else None
        payload = self.c.encrypt(canonical({**form,'recorded_brand':scope}),
                                 'geo-observation:'+project['id']+':'+observation_id)
        old = self.c.db.execute(
            'SELECT observation_id FROM geo_observations WHERE project=? AND source_ref=? AND question_id=?',
            (project['id'], source_ref, question_id),
        ).fetchone()
        if old:
            raise Conflict('GEO_OBSERVATION_ALREADY_RECORDED')
        self.c.db.execute('INSERT INTO geo_observations VALUES(?,?,?,?,?,?)',
                          (project['id'],observation_id,source_ref,question_id,payload,uid))
        return observation_id

    def observation(self, uid, body):
        if type(body) is not dict or set(body) != {'project_id','tenant_id','customer_id','observation_id'}:
            raise ValueError('GEO_OBSERVATION_READ_FIELDS')
        observation_id = identifier(body['observation_id'])
        with self.c.tx():
            project, _ = self.subject(uid, body, True)
            if not self.entitlement(project)['enabled']:
                raise Denied('GEO_ENTITLEMENT_REQUIRED')
            row = self.c.db.execute(
                'SELECT payload FROM geo_observations WHERE project=? AND observation_id=?',
                (project['id'],observation_id),
            ).fetchone()
            if not row:
                return 404, {'error':'GEO_OBSERVATION_NOT_FOUND'}
            payload = self.c.decrypt(row['payload'], 'geo-observation:'+project['id']+':'+observation_id)
            evidence = json.loads(payload)
            # Old observations lack a trustworthy site binding. Never infer it from today's project.
            brand = evidence.pop('recorded_brand',None)
            site = citation_key(brand['website']) if brand else None
            site_host = site[0] if site else None
            same_host = [url for url in evidence['citations']
                         if site_host and (citation_key(url) or (None,))[0]==site_host]
            return 200, {'observation_id':observation_id, 'method':'MANUAL', 'evidence':evidence,
                         'recorded_brand':brand,
                         'citation_review':{'registered_host':site_host,'same_host':same_host}}

    def command(self, uid, body):
        required = {'type','project_id','tenant_id','idempotency_key'}
        if type(body) is not dict or not required <= set(body) or set(body)-required-{'form','args','comment'}:
            raise ValueError('GEO_COMMAND_FIELDS')
        identifier(body['idempotency_key'])
        if body['type'] not in ACTIONS:
            raise ValueError('GEO_COMMAND_TYPE')
        if self.trial is not None and body['type'] not in ('SAVE_BRAND','IMPORT_OBSERVATION'):
            raise Denied('GEO_TRIAL_ACTION')
        with self.c.tx():
            p, role = self.subject(uid, body, True)
            entitlement = self.entitlement(p)
            if not entitlement['enabled']:
                raise Denied('GEO_ENTITLEMENT_REQUIRED')
            digest = hashlib.sha256(canonical(body)).hexdigest()
            old = self.c.db.execute('SELECT * FROM geo_commands WHERE project=? AND actor=? AND request_id=?', (p['id'],uid,body['idempotency_key'])).fetchone()
            if old:
                if old['digest'] != digest:
                    raise Conflict('GEO_IDEMPOTENCY_CONFLICT')
                if old['state'] != 'SUCCEEDED':
                    return {'state':'UNKNOWN','query_required':True,'idempotency_key':body['idempotency_key']}
                return json.loads(self.c.decrypt(old['result'], 'geo-command:'+p['id']+':'+uid+':'+body['idempotency_key']))
            if self.c.db.execute("SELECT 1 FROM geo_commands WHERE project=? AND actor=? AND state!='SUCCEEDED'", (p['id'],uid)).fetchone():
                raise Conflict('GEO_UNKNOWN_QUERY_REQUIRED')
            form = body.get('form')
            if body['type']=='SUBMIT_DRAFT':
                fields = self.submit_draft(uid,p,entitlement,form)
                event = 'GEO_DRAFT_SUBMITTED'
            elif body['type']=='GENERATE_DRAFT':
                fields = self.queue_draft(uid,p,entitlement,form)
                event = 'GEO_DRAFT_QUEUED'
            elif body['type']=='IMPORT_OBSERVATION':
                observation_id = self.import_observation(uid,p,form)
                fields = {'observation_id':observation_id, 'method':'MANUAL'}
                event = 'GEO_OBSERVATION_IMPORTED'
            elif body['type']=='SAVE_SAMPLING':
                revision = self.save_sampling(p,form,entitlement['sampling_profiles'])
                fields = {'revision':revision, 'method':'SAMPLING'}
                event = 'GEO_SAMPLING_SAVED'
            elif body['type']=='REFRESH_DIAGNOSIS':
                run_id = self.queue_search(uid,p,entitlement,form)
                fields = {'run_id':run_id,'method':'SEARCH_RUN'}
                event = 'GEO_SEARCH_QUEUED'
            elif body['type']=='SAVE_BRAND':
                if type(form) is not dict or set(form) != {'name','website'}:
                    raise ValueError('GEO_BRAND_FIELDS')
                if self.trial is not None and (form['name']!='玄钧AI新' or form['website'] not in (
                        'https://xuanjunai.xin','https://xuanjunai.xin/')):
                    raise Denied('GEO_TRIAL_BRAND')
                safe_text(form['name'],150)
                if form['website'] != '':safe_text(form['website'],2000)
                if not form['name'].strip() or (form['website'] and not form['website'].startswith('https://')):
                    raise ValueError('GEO_BRAND_INPUT')
                old_brand = self.brand(p)
                if old_brand and any(old_brand[key]!=form[key] for key in ('name','website')):
                    pending = self.c.db.execute('SELECT state FROM geo_search_runs WHERE project=? ORDER BY rowid DESC LIMIT 1',
                                                (p['id'],)).fetchone()
                    if pending and pending['state'] in ('QUEUED','RUNNING','UNKNOWN'):
                        raise Conflict('GEO_SEARCH_RUN_OUTCOME_UNKNOWN' if pending['state']=='UNKNOWN' else 'GEO_SEARCH_RUN_ACTIVE')
                revision = old_brand['revision']+1 if old_brand else 1
                self.c.db.execute('INSERT OR REPLACE INTO geo_brand VALUES(?,?,?)', (p['id'],revision,self.c.encrypt(canonical(form), 'geo-brand:'+p['id'])))
                self.c.db.execute('DELETE FROM geo_site_checks WHERE project=?',(p['id'],))
                if entitlement.get('site_check_url') and entitlement['site_check_url'].rstrip('/')==form['website'].rstrip('/'):
                    self.c.db.execute("INSERT INTO geo_site_checks VALUES(?,?,?,'QUEUED',NULL)",(p['id'],revision,uid))
                fields = {'revision':revision}
                event = 'GEO_BRAND_SAVED'
            else:
                raise Unavailable('GEO_DOMAIN_NOT_CONNECTED')
            result = {'state':'SUCCEEDED','idempotency_key':body['idempotency_key'],**fields}
            self.c.db.execute('INSERT INTO geo_commands VALUES(?,?,?,?,?,?)', (p['id'],uid,body['idempotency_key'],digest,'SUCCEEDED',self.c.encrypt(canonical(result), 'geo-command:'+p['id']+':'+uid+':'+body['idempotency_key'])))
            self.c.audit(p['id'],uid,event,body['idempotency_key'])
            return result

    def handle(self, uid, method, operation, body):
        if method != 'POST':
            return 405, {'error':'POST_REQUIRED'}
        if operation == 'geo/observation':
            return self.observation(uid,body)
        if operation == 'geo/search-receipt':
            return self.search_receipt(uid,body)
        if operation == 'geo/search-compare':
            return self.compare_search(uid,body)
        if operation == 'geo/snapshot':
            return 200, self.snapshot(uid,body)
        if operation == 'geo/command-status':
            return 200, self.command_status(uid, body)
        if operation == 'geo/command':
            result = self.command(uid,body)
            return (202 if result['state']=='UNKNOWN' else 200), result
        return 404, {'error':'NOT_FOUND'}
