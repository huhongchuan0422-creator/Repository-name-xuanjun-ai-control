"""LOCAL_ONLY mail isolation entry tests for the original startup chain.

Synthetic only: no provider, no network, no subprocess, no production path, no
real secret. Unlike the reviewed hosted suites, nothing here patches the mail
transport: the LOCAL_ONLY chain runs through the real factory -> install_mail ->
register/deliver_outbox entries and the real local sink adapter persists the
synthetic message metadata to disk; the independent readback interface then
reads that persisted metadata back. A sink record is a local persistence proof,
never a real-email delivery claim (network_delivery is False by construction).
"""
import base64,json,sqlite3,tempfile,unittest
from pathlib import Path
from unittest.mock import patch
from scripts import pr122_customer_ops as ops
from scripts.pr122_customer_core import Center,Denied
from scripts.community_mail_delivery import (MailDelivery,ProviderBinding,LOCAL_PROVIDER,
    local_sink_configuration,read_local_sink)

PROFILE='OFFICIAL_LOGIN_ONLY_V1'
SYNTH_EMAIL='local-sink-probe@local-mail.invalid'
SYNTH_PASSWORD='***'
SMTP_SHAPE={'host':'smtp.local-mail.invalid','port':587,'tls_mode':'starttls',
    'username':'probe@local-mail.invalid','sender':'sink@local-mail.invalid',
    'password':'SYNTHETIC…URE'}

def encoded(byte:int)->str:return base64.b64encode(bytes([byte])*32).decode('ascii')

def local_config(root:Path,sink:Path,**over)->dict:
    value={'deployment_profile':PROFILE,
        'keys':{'synthetic-local-mail-key':encoded(17)},'active_key':'synthetic-local-mail-key',
        'providers':{'smtp':dict(SMTP_SHAPE)},
        'local_mail':{'mode':'LOCAL_ONLY','root':str(root),'sink':str(sink)}}
    value.update(over);return value

def write_config(path:Path,root:Path,sink:Path,**over)->Path:
    path.write_text(json.dumps(local_config(root,sink,**over)));return path

class NoNetwork(Exception):pass

def network_guard():
    # Any socket attempt during the LOCAL_ONLY chain must explode, proving the
    # adapter never reaches a real supplier.
    def deny(*a,**k):raise NoNetwork('LOCAL_SINK_NETWORK_FORBIDDEN')
    return [patch('socket.socket',side_effect=deny),patch('socket.create_connection',side_effect=deny),
            patch('smtplib.SMTP',side_effect=deny),patch('smtplib.SMTP_SSL',side_effect=deny),
            patch('urllib.request.urlopen',side_effect=deny)]

class LocalMailSink(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.ws=Path(self.temp.name)/'ws';self.root=self.ws/'center';self.sink=self.ws/'sink'
        self.cfg=write_config(Path(self.temp.name)/'local.json',self.root,self.sink)
        for guard in network_guard():guard.start();self.addCleanup(guard.stop)

    def test_drain_persists_metadata_via_real_adapter_then_independent_readback(self):
        result=ops.local_mail_command('local-mail-drain',str(self.cfg))
        self.assertEqual(result['profile'],PROFILE)
        self.assertIs(result['network_delivery'],False)
        # The sink directory is real file IO produced inside the original chain.
        files=list(self.sink.glob('*.json'));self.assertEqual(len(files),1)
        record=json.loads(files[0].read_text())
        self.assertEqual(record['record'],'XJ-LOCAL-MAIL-SINK-V1')
        self.assertIs(record['network_delivery'],False)
        self.assertEqual(record['kind'],'VERIFY')
        self.assertTrue(record['attempt_id'] and record['submission_key'])
        # Metadata only: no recipient address, verification token, password or body bytes.
        blob=json.dumps(record)+json.dumps(result)
        for leak in (SYNTH_EMAIL,'password','token','SYNTHETIC','secret'):
            self.assertNotIn(leak.lower(),blob.lower())
        # Independent readback: separate interface, keys/credentials deliberately absent.
        stripped=write_config(Path(self.temp.name)/'readback.json',self.root,self.sink)
        read=json.loads(stripped.read_text())
        for field in ('keys','active_key','providers','deployment_profile'):read.pop(field)
        stripped.write_text(json.dumps(read))
        back=ops.local_mail_command('local-mail-readback',str(stripped))
        self.assertIs(back['network_delivery'],False)
        self.assertEqual(len(back['records']),1)
        control=back['records'][0]['control_state']
        self.assertEqual(control['outcome'],'ACCEPTED')
        self.assertEqual(control['detail'],'LOCAL_SINK_PERSISTED')
        self.assertEqual(control['provider'],LOCAL_PROVIDER)
        self.assertEqual(control['outbox_status'],'ACCEPTED')
        self.assertTrue(control['message_key'].startswith('outbox:'))

    def test_receipt_and_worker_drain_reuse_original_model(self):
        ops.local_mail_command('local-mail-drain',str(self.cfg))
        center=Center(self.root,{'synthetic-local-mail-key':bytes([17])*32},'synthetic-local-mail-key')
        try:
            bindings,transports=local_sink_configuration(self.sink)
            delivery=MailDelivery(center.db,bindings,transports,clock=center.clock)
            self.assertTrue(delivery.ready)
            row=center.db.execute('SELECT id,status FROM outbox ORDER BY at DESC LIMIT 1').fetchone()
            self.assertEqual(row['status'],'ACCEPTED')
            self.assertTrue(center.db.execute('SELECT 1 FROM mail_provider_attempts WHERE provider=?',(LOCAL_PROVIDER,)).fetchone())
            self.assertTrue(center.db.execute('SELECT 1 FROM mail_idempotency WHERE message_key=?',('outbox:'+row['id'],)).fetchone())
            # drain_outbox is the original worker entry: no stranded PENDING row remains.
            center.db.row_factory=sqlite3.Row
            self.assertEqual(
                [r['status'] for r in center.db.execute('SELECT status FROM outbox')],['ACCEPTED'])
        finally:center.db.close()

    def test_local_entry_is_exclusive_paths_and_production_untouched(self):
        with self.assertRaises(Denied):ops.local_mail_command('local-mail-drain',str(write_config(
            Path(self.temp.name)/'prod1.json',Path('/var/lib/xuanjun-customer-center'),self.sink)))
        with self.assertRaises(Denied):ops.local_mail_command('local-mail-drain',str(write_config(
            Path(self.temp.name)/'prod2.json',self.root,Path('/etc/xuanjun-customer-center/sink'))))
        with self.assertRaises(Denied):ops.local_mail_command('local-mail-drain',str(
            write_config(Path(self.temp.name)/'bad-mode.json',self.root,self.sink,
                local_mail={'mode':'HOSTED','root':str(self.root),'sink':str(self.sink)})))
        # Absent field keeps the original production defaults byte-for-byte.
        self.assertIsNone(ops.local_isolation({'deployment_profile':PROFILE}))
        self.assertEqual(ops.isolated_root({'deployment_profile':PROFILE}),ops.ROOT)
        # Every created path lives strictly inside the exclusive workspace.
        ops.local_mail_command('local-mail-drain',str(self.cfg))
        for created in (self.root,self.sink):
            self.assertTrue(created.exists())
            self.assertTrue(str(created).startswith(str(self.ws)))
            self.assertNotEqual(str(created),str(ops.ROOT))
        self.assertFalse(Path('/var/lib/xuanjun-customer-center').exists() and any(
            (Path('/var/lib/xuanjun-customer-center')).glob('center.sqlite*')))

    def test_hosted_and_local_channels_cannot_mix(self):
        hosted=ProviderBinding('Resend','synthetic','HTTP','https://api.resend.com',
            {'daily':100,'monthly':3000},True)
        bindings,transports=local_sink_configuration(self.sink)
        center=Center(self.ws/'mix',{'synthetic-local-mail-key':bytes([17])*32},'synthetic-local-mail-key')
        try:
            with self.assertRaisesRegex(ValueError,'LOCAL_SINK_CHANNEL_SEPARATION_REQUIRED'):
                MailDelivery(center.db,[hosted,*bindings],{('Resend','synthetic'):object(),**transports})
        finally:center.db.close()
        # The hosted configuration builder can never mint a LOCAL sink binding:
        # transport 'LOCAL' is not an allowed hosted endpoint shape at all.
        config={'version':1,'endpoint_allowlist':['/sink'],'bindings':[
            {'provider':LOCAL_PROVIDER,'account_id':'a','transport':'LOCAL','endpoint':'/sink',
             'quota_scope':'q','from_address':'x@local-mail.invalid','secret_ref':'secretref:///x'}]}
        from scripts.community_mail_delivery import build_mail_configuration
        with self.assertRaises(ValueError):build_mail_configuration(config,lambda *a:{'readback':{}})
        # Hosted bindings keep requiring their reviewed shapes.
        with self.assertRaisesRegex(ValueError,'AUTHENTICATED_PROVIDER_BINDING_REQUIRED'):
            ProviderBinding('Bogus-Provider','synthetic','HTTP','https://api.resend.com',{'daily':100,'monthly':3000},True)
        with self.assertRaisesRegex(ValueError,'HTTP_OR_SMTP_TRANSPORT_REQUIRED'):
            ProviderBinding('Resend','synthetic','LOCAL','/sink',{'daily':100,'monthly':3000},True)

class LocalMailEffectStatusChain(unittest.TestCase):
    """只读effect/status -> 单次LOCAL_ONLY合成drain -> metadata-only读回 adapter.
    Synthetic only, same guards as above: no network, no production path, no real
    secret. Status must be provably read-only and must never re-execute UNKNOWN."""
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.ws=Path(self.temp.name)/'ws';self.root=self.ws/'center';self.sink=self.ws/'sink'
        self.cfg=write_config(Path(self.temp.name)/'local.json',self.root,self.sink)
        for guard in network_guard():guard.start();self.addCleanup(guard.stop)

    def workspace_state(self):
        # Semantic proof of zero re-execution: persisted sink record bytes plus
        # the isolated control rows. SQLite may refresh transient -shm/-wal side
        # files on any reader connection (mode=ro included, identical to the
        # reviewed readback join), so those are not application-state writes.
        sinks={str(p.name):p.read_bytes() for p in sorted(self.sink.glob('*.json'))} if self.sink.exists() else {}
        db_path=self.root/'center.sqlite'
        rows=None
        if db_path.exists():
            db=sqlite3.connect('file:'+str(db_path)+'?mode=ro',uri=True)
            try:rows=(db.execute('SELECT COUNT(*) FROM mail_provider_attempts').fetchone()[0],
                      db.execute('SELECT COUNT(*) FROM outbox').fetchone()[0],
                      tuple(sorted(tuple(r) for r in db.execute('SELECT id,outcome,detail FROM mail_provider_attempts'))))
            finally:db.close()
        return {'sinks':sinks,'rows':rows}

    def test_status_is_read_only_binds_implementation_and_needs_no_keys(self):
        before=self.workspace_state()
        st=ops.local_mail_command('local-mail-status',str(self.cfg))
        self.assertEqual(st['protocol'],'XJ-LOCAL-MAIL-EFFECT-STATUS-V1')
        self.assertIs(st['network_delivery'],False)
        self.assertEqual(st['effect_scope'],'LOCAL_PERSISTENCE_ONLY')
        self.assertEqual(st['effect'],'NO_EFFECT_YET')
        self.assertEqual(st['sink']['records'],[])
        # Read-only probe creates nothing at all: no root, no sink, no db.
        self.assertEqual(self.workspace_state(),before)
        self.assertFalse(self.root.exists());self.assertFalse(self.sink.exists())
        # Keys/credentials deliberately absent: status is a plain read interface.
        stripped=write_config(Path(self.temp.name)/'status-nokeys.json',self.root,self.sink)
        read=json.loads(stripped.read_text())
        for field in ('keys','active_key','providers','deployment_profile'):read.pop(field)
        stripped.write_text(json.dumps(read))
        self.assertEqual(ops.local_mail_command('local-mail-status',str(stripped))['effect'],'NO_EFFECT_YET')
        # After the single drain the same read-only probe reports persistence and
        # the implementation digests an install caller binds against.
        ops.local_mail_command('local-mail-drain',str(self.cfg))
        state_after_drain=self.workspace_state()
        st2=ops.local_mail_command('local-mail-status',str(self.cfg))
        self.assertEqual(st2['effect'],'LOCAL_PERSISTED')
        self.assertEqual(len(st2['sink']['records']),1)
        control=st2['sink']['records'][0]['control_state']
        self.assertEqual(control['outcome'],'ACCEPTED')
        self.assertEqual(control['detail'],'LOCAL_SINK_PERSISTED')
        self.assertEqual(control['outbox_status'],'ACCEPTED')
        self.assertEqual(st2['outbox_statuses'].get('ACCEPTED'),1)
        self.assertEqual(self.workspace_state(),state_after_drain)  # no state writes
        from scripts.pr122_customer_core import digest as dig
        self.assertEqual(st2['implementation_sha256']['scripts/pr122_customer_ops.py'],dig(Path(ops.__file__).read_bytes()))
        import scripts.community_mail_delivery as mail_module
        self.assertEqual(st2['implementation_sha256']['scripts/community_mail_delivery.py'],dig(Path(mail_module.__file__).read_bytes()))

    def test_verify_chain_single_drain_metadata_only(self):
        res=ops.local_mail_command('local-mail-verify',str(self.cfg))
        self.assertEqual(res['protocol'],'XJ-LOCAL-MAIL-VERIFY-V1')
        self.assertIs(res['network_delivery'],False)
        self.assertEqual(res['status']['effect'],'NO_EFFECT_YET')  # step 1 read-only
        self.assertEqual(res['drain']['register'],'CHECK_VERIFICATION_CHANNEL')  # step 2 once
        self.assertIs(res['readback']['network_delivery'],False)   # step 3 metadata only
        self.assertEqual(len(res['readback']['records']),1)
        self.assertEqual(res['readback']['records'][0]['control_state']['outcome'],'ACCEPTED')
        files=list(self.sink.glob('*.json'));self.assertEqual(len(files),1)
        blob=json.dumps(res)
        for leak in (SYNTH_EMAIL,'password','token','SYNTHETIC','secret'):
            self.assertNotIn(leak.lower(),blob.lower())

    def test_status_reports_uncertain_without_reexecution(self):
        ops.local_mail_command('local-mail-drain',str(self.cfg))
        # Synthetic uncertainty in the isolated workspace only: mark the attempt
        # UNKNOWN (simulating an uncertain provider state after restart).
        db=sqlite3.connect(self.root/'center.sqlite')
        db.execute("UPDATE mail_provider_attempts SET outcome='UNKNOWN'");db.commit();db.close()
        before=self.workspace_state()
        st=ops.local_mail_command('local-mail-status',str(self.cfg))
        self.assertEqual(st['effect'],'UNCERTAIN_RECONCILE_REQUIRED')
        # Honest silence, no auto re-drive: identical workspace state afterwards.
        self.assertEqual(self.workspace_state(),before)
        self.assertEqual(len(list(self.sink.glob('*.json'))),1)

    def test_status_and_verify_reject_production_shapes(self):
        with self.assertRaises(Denied):ops.local_mail_command('local-mail-status',str(write_config(
            Path(self.temp.name)/'prod-status.json',Path('/var/lib/xuanjun-customer-center'),self.sink)))
        with self.assertRaises(Denied):ops.local_mail_command('local-mail-verify',str(write_config(
            Path(self.temp.name)/'prod-verify.json',self.root,Path('/etc/xuanjun-customer-center/sink'))))
        with self.assertRaises(Denied):ops.local_mail_command('local-mail-status',str(
            write_config(Path(self.temp.name)/'hosted.json',self.root,self.sink,
                local_mail={'mode':'HOSTED','root':str(self.root),'sink':str(self.sink)})))

if __name__=='__main__':unittest.main()
