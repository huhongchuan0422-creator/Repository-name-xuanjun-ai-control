"""Add verified native stores to the existing platform merchant list."""
import ast


NATIVE_TARGETS = r"""    def _native_targets(self, grant, static_targets):
        service = getattr(self.operations, 'onboarding', None)
        if service is None or service.wechat_applyment is None:
            return {}
        registered_scopes = {merchant_key(target['scope']) for target in static_targets.values()}
        rows = self.center.db.execute(
            """SELECT project,user_id,subject_idx,payload FROM links
               WHERE channel='COMMUNITY_MERCHANT_OPENING' AND active=1"""
        ).fetchall()
        targets = {}
        for application, owner, key, payload in rows:
            try:
                opening = service._decode(payload,'community-opening:'+key+':'+application)
                if (opening.get('provenance') != 'WECHAT_FINISHED_NATIVE_STORE_V1'
                        or opening.get('state') != 'OPENED'
                        or opening.get('project') != grant['project']
                        or opening.get('origin_tenant') != grant['tenant']):
                    continue
                from scripts.native_lifecycle import read_opened
                verified = read_opened(service,self.operations,application,owner)
            except (PermissionError, ValueError):
                continue
            if not verified or verified.get('project') != grant['project']:
                continue
            name, scope = verified['workspace'], verified['scope']
            if (not re.fullmatch(r'wxw_[0-9a-f]{48}',name) or merchant_key(scope) != key
                    or name in static_targets or name in targets or key in registered_scopes):
                continue
            targets[name] = {'scope':scope,'user_id':owner}
            registered_scopes.add(key)
        return targets

"""


def integrate_merchant_reads(source):
    if 'def _native_targets(' in source:
        raise ValueError('Native merchant listing already present')
    anchor = '    def _read(self,g,identity):'
    listing = "            if op=='platform_merchants':\n"
    if source.count(anchor) != 1 or source.count(listing) != 1:
        raise ValueError('Original merchant directory anchors changed')
    candidate = source.replace(anchor, NATIVE_TARGETS + anchor, 1)
    candidate = candidate.replace(listing, listing + '                targets.update(self._native_targets(g,targets))\n', 1)
    compile(ast.parse(candidate), '<platform-merchants>', 'exec')
    return candidate
