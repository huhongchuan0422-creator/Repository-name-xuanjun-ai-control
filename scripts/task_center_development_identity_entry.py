"""Original task-scoped identity source -> existing development-only bootstrap.

Selectors reference already-custodied files. No accounts, passwords, grants,
keys, profile migration, SSO bridge or arbitrary provider plugin is created.
"""
import argparse
import sys
from task_center_provenance_source import HostProvenanceSource,DevelopmentExecutorMapper,SOURCE_REF
from task_center_mcp_development import DevelopmentHost,_read_host_json
from task_center_handoff_launch import development_main, main as handoff_main


def main(argv=None):
    parser=argparse.ArgumentParser(add_help=False,allow_abbrev=False)
    parser.add_argument('--anchor-public-key-file',required=True)
    parser.add_argument('--host-provenance-config-file',required=True)
    selected,app_argv=parser.parse_known_args(sys.argv[1:] if argv is None else argv)
    selectors=argparse.ArgumentParser(add_help=False,allow_abbrev=False)
    selectors.add_argument('--mcp-development-config-file',required=True)
    selectors.add_argument('--handoff-runtime-config-file')
    development,_=selectors.parse_known_args(app_argv)
    source=HostProvenanceSource(selected.anchor_public_key_file,selected.host_provenance_config_file)
    config=_read_host_json(development.mcp_development_config_file,'DEVELOPMENT_HOST_CONFIG')
    # Read the existing protected binding for identity mapping only; the original
    # development_main performs the complete config/contract/runner bootstrap.
    bindings=DevelopmentHost(config.get('bindings'))
    mapper=DevelopmentExecutorMapper(source,bindings)
    if development.handoff_runtime_config_file is not None:
        # The existing full host consumes its own protected selector/contracts.
        # Source/mapper stay the same verified objects; no authority is created.
        return handoff_main(app_argv,provenance_source=source,principal_mapper=mapper)
    return development_main(app_argv,issuer=SOURCE_REF,provenance_source=source,principal_mapper=mapper)


if __name__=='__main__':
    try:raise SystemExit(main())
    except Exception:
        sys.stderr.write('FORMAL_DEVELOPMENT_IDENTITY_UNAVAILABLE\n')
        raise SystemExit(69)
