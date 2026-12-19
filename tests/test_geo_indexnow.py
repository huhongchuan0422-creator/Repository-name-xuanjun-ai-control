import json
import sqlite3
import unittest
from unittest.mock import Mock
from scripts.geo_indexnow import prepare, notify


class IndexNowTests(unittest.TestCase):
    def setUp(self):
        self.host='example.invalid'
        self.url='https://example.invalid/en/projects/item/'
        self.key='synthetic-token'
        self.source={'url':self.url,'sha256':'a'*64,'self_canonical':True,'status':'200',
                     'meta_noindex':False,'in_sitemap':True}
        self.page={'http_status':200,'readable':True,'canonical':'SELF','noindex':False,
                   'html_sha256':'a'*64}
        self.db=sqlite3.connect(':memory:')
        self.addCleanup(self.db.close)
        self.send=Mock(return_value=200)

    def fetch(self,host,path,limit):
        self.assertEqual(host,self.host)
        return {'/robots.txt':b'User-agent: *\nAllow: /\nSitemap: https://example.invalid/sitemap.xml',
                '/sitemap.xml':('<urlset><url><loc>'+self.url+'</loc></url></urlset>').encode(),
                '/synthetic-token.txt':self.key.encode()}[path]

    def rows(self):
        return prepare(self.host,[self.source,self.source],self.fetch,lambda url:self.page)

    def submit(self,rows):
        return notify(self.host,rows,self.key,self.db,self.fetch,self.send)

    def test_deduplicate_receipt_and_new_revision(self):
        rows=self.rows()
        self.assertEqual(len(rows),1)
        self.assertEqual(self.submit(rows),{'state':'RECEIVED','attempted':1})
        self.send.assert_called_once_with({'host':self.host,'key':self.key,'urlList':[self.url]})
        self.assertNotIn(self.key,json.dumps(rows))
        self.assertEqual(self.submit(self.rows())['attempted'],0)
        self.page['html_sha256']=self.source['sha256']='b'*64
        self.send.return_value=202
        self.assertEqual(self.submit(self.rows())['state'],'KEY_CHECK_PENDING')
        self.assertEqual(self.submit(self.rows())['attempted'],0)
        self.assertEqual(self.send.call_count,2)

    def test_timeout_is_not_retried(self):
        self.send.side_effect=TimeoutError()
        self.assertEqual(self.submit(self.rows())['state'],'UNCONFIRMED')
        rows=self.rows()
        self.assertEqual(self.submit(rows)['attempted'],0)
        self.assertEqual(rows[0]['state'],'UNCONFIRMED')
        self.send.assert_called_once()

    def test_control_mismatch_never_sends(self):
        with self.assertRaisesRegex(ValueError,'OWNERSHIP_MISMATCH'):
            notify(self.host,self.rows(),self.key,self.db,lambda *_:b'other',self.send)
        self.send.assert_not_called()

    def test_no_private_or_foreign_targets(self):
        for suffix in ('/customer/workspace/geo/','/delivery/previews/a','/api/me','/p?secret',
                       '/p#fragment','/p/../api','/%61pi','@other.invalid/path'):
            with self.assertRaises(ValueError):
                prepare(self.host,[{**self.source,'url':'https://'+self.host+suffix}],self.fetch)

    def test_blocked_or_changed_pages_are_excluded(self):
        for changes in ({'http_status':301},{'readable':False},{'noindex':True},
                        {'canonical':'OTHER'},{'html_sha256':'c'*64}):
            rows=prepare(self.host,[self.source],self.fetch,lambda _:{**self.page,**changes})
            self.assertEqual(self.submit(rows)['attempted'],0)
        for replace in ({'/sitemap.xml':b'<urlset/>'},
                        {'/robots.txt':b'User-agent: bingbot\nDisallow: /en/\nSitemap: https://example.invalid/sitemap.xml'}):
            reader=Mock()
            rows=prepare(self.host,[self.source],lambda h,p,l:replace.get(p,self.fetch(h,p,l)),reader)
            self.assertEqual(rows[0]['state'],'DISCOVERY_RESTRICTED')
            reader.assert_not_called()
        self.send.assert_not_called()
