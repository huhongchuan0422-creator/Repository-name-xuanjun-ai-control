"""Start the customer mail surface on the existing protected Nginx socket."""

import argparse
from functools import partial

from scripts.community_mail_delivery import optional_mail_configuration
from scripts.community_mini_host_config import load_protected
from scripts.pr122_customer_http import serve
from scripts.pr122_customer_mail_adapter import local_center
from scripts.pr122_customer_ops import factory as configured_center
from scripts.pr122_customer_profile import profile


def serve_configured_customer(runtime_file, assets):
    runtime = load_protected(runtime_file)
    if "deployment_profile" not in runtime:
        raise ValueError("EXPLICIT_CUSTOMER_DEPLOYMENT_PROFILE_REQUIRED")
    deployment_profile = profile(runtime)
    provider_file = runtime.get("mail_provider_config")
    if provider_file is None:
        center = partial(local_center, runtime)
    else:
        mail_configuration = optional_mail_configuration(load_protected(provider_file))
        center = partial(configured_center, runtime, mail_configuration=mail_configuration)

    serve(center, None, assets, deployment_profile=deployment_profile)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--customer-runtime-config-file", required=True)
    parser.add_argument("--customer-assets-directory", required=True)
    args = parser.parse_args()
    serve_configured_customer(args.customer_runtime_config_file, args.customer_assets_directory)


if __name__ == "__main__":
    main()
