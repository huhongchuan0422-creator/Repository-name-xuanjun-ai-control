"""Resolve platform mall payees through the existing signed merchant opening."""

import re

from scripts.community_fixed_cashier_web_store import LOCATOR


def attach_platform_mall(application, config):
    """Attach the approved mall to the original cashier and consumer scope."""
    identity = application.identity
    scene, project, scope = (config[key] for key in ('scene', 'merchant_project', 'scope'))
    registered = identity.scenes.get(scene)
    if (registered is None or registered['project'] != project
            or identity.runtime.bindings.get(registered['principal']) != scope
            or type(config['sales_enabled']) is not bool):
        raise PermissionError('ORIGINAL_PLATFORM_MALL_SCENE_REQUIRED')
    cashier = application.web_cashier
    payments = application.gateway.payments
    if cashier.fixed.prepay.reader is not payments.prepay.reader:
        raise PermissionError('ORIGINAL_MALL_PAYEE_READER_REQUIRED')
    if getattr(application.commerce, 'platform_mall_scope', None) is not None:
        raise ValueError('MALL_ALREADY_ATTACHED')
    initial_payee = {key: config[key] for key in ('merchant_locator', 'sub_mchid', 'payee_name')}
    def configured_payee(candidate_project, candidate_scope, candidate_scene):
        if (candidate_project, candidate_scope, candidate_scene) == (project, scope, scene):
            return dict(initial_payee)
        return None
    resolver = MallPaymentBinding(application, payments.prepay.reader, cashier._stores, configured_payee)
    resolver.sales_enabled = config['sales_enabled']
    resolver.settings_scene = scene
    resolver.payee_choices = config.get('payee_choices', [])
    resolver.install({config['display_number']: dict(project=project, scope=scope, scene=scene,
        item_id=config['item_id'], pickup_address=config['pickup_address'])})
    application.commerce.platform_mall_scope = (project, scope)
    if scene == 'f-love-mall':
        from scripts.community_wechat_sp_actions import ProviderActions
        actions = application.provider_actions
        if actions is None:
            # Keep original-order refunds private to the mall, outside generic provider routes.
            actions = ProviderActions(application.commerce.operations, payments.prepay.reader, {},
                                      mall_commerce=application.commerce)
        application.commerce.mall_refund_actions = actions
    return resolver


class MallPaymentBinding:
    def __init__(self, application, reader, opened_store, configured_payee):
        self.application = application
        self.reader = reader
        self.opened_store = opened_store
        self.configured_payee = configured_payee
        self.sales_enabled = True
        self.settings_scene = None
        self.payee_choices = []

    def install(self, showcase_links=None):
        commerce = self.application.commerce
        payments = self.application.gateway.payments
        if (self.application.server is not None or commerce is None or payments is None
                or payments.commerce is not commerce or payments.prepay.reader is not self.reader):
            raise ValueError('ORIGINAL_MALL_PAYMENT_HOST_REQUIRED')
        commerce.resolve_platform_mall_payment = self
        commerce.platform_mall_payment_settings = self.settings
        if showcase_links:
            links = dict(showcase_links)
            def pickup_address(project, scope, scene):
                for link in links.values():
                    if (link['project'], link['scope'], link['scene']) == (project, scope, scene):
                        address = link.get('pickup_address')
                        return address.strip() if isinstance(address, str) and 0 < len(address.strip()) <= 300 else None
                return None
            commerce.platform_mall_pickup_address = pickup_address
            def decorate(record):
                display_number = record.get('display_number')
                link = links.get(display_number)
                if link is None:
                    return record
                return self.decorate_showcase(record, display_number=display_number, **link)
            commerce.decorate_platform_mall_showcase = decorate
        return self

    def public_offer(self, project, scope, scene, item_id):
        commerce = self.application.commerce
        if not commerce.is_platform_mall(project, scope) or self(project, scope, scene) is None:
            return None
        price = commerce._read(scope, project, 'PRODUCT', item_id)
        if not price or not price['enabled'] or price['stock'] <= 0:
            return None
        try:
            commerce._catalog_item(scope, item_id)
        except (PermissionError, ValueError):
            return None
        return dict(platform_self_operated=True, scene=scene, item_id=item_id,
                    revision=price['revision'], unit_minor=price['unit_minor'])

    def decorate_showcase(self, record, *, display_number, project, scope, scene, item_id, pickup_address=None):
        if (record.get('platform_showcase') is not True
                or record.get('display_number') != display_number
                or not isinstance(record.get('showcase_item'), dict)):
            return record
        offer = self.public_offer(project, scope, scene, item_id)
        item = record['showcase_item']
        if (offer is None or item.get('unit_minor') != offer['unit_minor']
                or not isinstance(pickup_address, str) or not 0 < len(pickup_address.strip()) <= 300):
            return record
        return dict(record, showcase_item=dict(item, purchase_offer=offer))

    def __call__(self, project, scope, mall_scene):
        if not self.sales_enabled:
            return None
        config = (self.application.commerce._read(scope, project, 'MALL_PAYEE', mall_scene)
                  or self.configured_payee(project, scope, mall_scene))
        if config is None:
            return None
        return self.verify_payee(project, config)

    def settings(self, grant, operation, params):
        options_requested = operation == 'mall_payee_options' and params == {}
        scene = self.settings_scene if options_requested else params.get('scene') if isinstance(params, dict) else None
        identity = self.application.identity
        registered = identity.scenes.get(scene) if isinstance(scene, str) else None
        if (grant['role'] != 'PLATFORM_OWNER' or registered is None
                or registered['project'] != grant['project']
                or identity.runtime.bindings.get(registered['principal']) != grant['scope']):
            raise PermissionError('PLATFORM_MALL_SETTINGS_SCOPE_REQUIRED')
        initial_payee = self.configured_payee(grant['project'], grant['scope'], scene)
        if initial_payee is None:
            raise PermissionError('PLATFORM_MALL_SETTINGS_SCOPE_REQUIRED')
        commerce = self.application.commerce
        def read():
            return (commerce._read(grant['scope'], grant['project'], 'MALL_PAYEE', scene)
                    or initial_payee)
        def available_payees(current):
            choices = {}
            for entry in (initial_payee, *self.payee_choices, current):
                if (not isinstance(entry, dict) or not isinstance(entry.get('merchant_locator'), str)
                        or not LOCATOR.fullmatch(entry['merchant_locator'])
                        or not isinstance(entry.get('sub_mchid'), str)
                        or not re.fullmatch(r'[0-9]{6,32}', entry['sub_mchid'])
                        or not isinstance(entry.get('payee_name'), str)
                        or not 1 <= len(entry['payee_name'].strip()) <= 100):
                    continue
                if self.verify_payee(grant['project'], entry) is not None:
                    choices[entry['merchant_locator']] = {
                        'merchant_locator': entry['merchant_locator'],
                        'sub_mchid': entry['sub_mchid'],
                        'payee_name': entry['payee_name'].strip(),
                    }
            return choices
        if options_requested:
            return {'scene': scene, 'merchants': list(available_payees(read()).values())}
        if operation == 'mall_payee_read' and set(params) == {'scene'}:
            return read()
        if (operation != 'mall_payee_save'
                or set(params) != {'scene', 'expected_revision', 'merchant_locator', 'sub_mchid', 'payee_name'}
                or type(params['expected_revision']) is not int
                or not isinstance(params['merchant_locator'], str)
                or not LOCATOR.fullmatch(params['merchant_locator'])
                or not isinstance(params['sub_mchid'], str)
                or not re.fullmatch(r'[0-9]{6,32}', params['sub_mchid'])
                or not isinstance(params['payee_name'], str) or not 1 <= len(params['payee_name'].strip()) <= 100):
            raise ValueError('INVALID_MALL_PAYEE_SETTINGS')
        with commerce.center.tx():
            old = read()
            revision = old.get('revision', 0) if old else 0
            if revision != params['expected_revision']:
                raise ValueError('MALL_PAYEE_SETTINGS_VERSION_CONFLICT')
            selected = available_payees(old).get(params['merchant_locator'])
            if (selected is None or selected['sub_mchid'] != params['sub_mchid']
                    or selected['payee_name'] != params['payee_name'].strip()):
                raise PermissionError('VERIFIED_MALL_PAYEE_REQUIRED')
            record = dict(selected, revision=revision + 1)
            commerce._save(grant['scope'], grant['project'], grant['user_id'], 'MALL_PAYEE', scene, record, True)
            commerce.center.audit(grant['project'], grant['user_id'], 'MALL_PAYEE_SAVED', scene)
            if 'portal_actor' in grant:
                commerce.center.audit(grant['project'], grant['portal_actor'], 'PORTAL_MALL_PAYEE_SAVED', scene)
        return record

    def verify_payee(self, project, config):
        identity = self.application.identity
        try:
            opening = self.opened_store(config['merchant_locator'])
        except PermissionError:
            return None
        if (opening.project != project or opening.sp_mchid != self.reader._mchid
                or opening.sub_mchid != config['sub_mchid']):
            return None
        return {
            'sp_mchid': self.reader._mchid,
            'sp_appid': identity.appid,
            'sub_mchid': opening.sub_mchid,
            'description': '爱心商城',
            'notify_url': opening.notify_url,
            'payee_name': config['payee_name'],
        }
