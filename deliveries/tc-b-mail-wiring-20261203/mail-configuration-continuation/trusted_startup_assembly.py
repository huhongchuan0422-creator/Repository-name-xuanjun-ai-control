"""Maintenance-only startup wiring candidate; no secret resolution or IO at import.
Caller supplies already-constructed original bindings/transports and existing
TC/config/source objects. This file does not create an identity or send mail.
"""
from scripts.task_center_pr122_mail_boundary import make_b_server


def assemble_b_server(*tc_args, protected_config, assets, source_identity,
                      bindings, transports, **existing_tc_options):
    """Pass explicit original mail_configuration to the unchanged B constructor.

    Construct bindings/transports once in the existing trusted startup caller,
    using its already-authorized resolver/transport contract, not HTTP input.
    This candidate deliberately implements no credential loader or CLI login.
    """
    return make_b_server(
        *tc_args, protected_config=protected_config, assets=assets,
        source_identity=source_identity,
        mail_configuration=(bindings, transports), **existing_tc_options)
