"""Keep the portal cookie and newly issued administrator session on the same clock."""

def upgrade(source):
    start = "            result=community_login(self.center,body['email'],body['password'])\n"
    cookie = "            cookie=COOKIE+'='+result['token']+'; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=3600'"
    if source.count(start) != 1 or source.count(cookie) != 1:
        raise ValueError('Expected the original portal login and cookie issuance')
    extended = """            from scripts.community_admin_authority import CommunityAdminAuthority
            from scripts.pr122_customer_core import digest
            lifetime=3600
            authority=getattr(self.center,'community_admin_authority',None)
            if type(authority) is CommunityAdminAuthority and authority.c is self.center:
                with self.center.tx():
                    try:
                        grant=authority.authority(result['user_id'])
                    except PermissionError:
                        grant=None
                    if grant is not None and grant['kind'] in ('ROOT','DELEGATE'):
                        lifetime=12*60*60
                        changed=self.center.db.execute(
                            'UPDATE sessions SET expires=? WHERE token=? AND user_id=? AND expires>?',
                            (self.center.now()+lifetime,digest(result['token'].encode()),result['user_id'],self.center.now()),
                        )
                        if changed.rowcount!=1:raise PermissionError('NEW_ADMIN_SESSION_NOT_FOUND')
"""
    updated = source.replace(start, start + extended, 1)
    updated = updated.replace(cookie, cookie.removesuffix("3600'") + "'+str(lifetime)", 1)
    compile(updated, 'community-web-session-12h.py', 'exec')
    return updated
