"""LOCAL_ONLY factory injection for the existing PR122 HTTP/App boundary.
No listener, account creation, provider call or TC session translation at import.
Caller/target authority remains with the existing installer and TC writer.
"""
from scripts import pr122_customer_ops as ops
from scripts.pr122_customer_core import Denied
from scripts.community_mail_delivery import local_sink_configuration


def local_center(config):
    """Return a fresh d3 Center using the one config root/sink and old mail adapter.
    Caller closes center.db, as the existing PR122 App already does per request.
    Config and keys must come from the existing protected caller, never HTTP JSON.
    """
    isolation=ops.local_isolation(config)
    if isolation is None:
        raise Denied('LOCAL_ONLY_ENTRY_REQUIRED')
    return ops.factory(config,mail_configuration=local_sink_configuration(isolation['sink']))
