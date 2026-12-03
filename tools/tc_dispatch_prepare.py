"""Offline synthetic input export only; never invokes startup or task execution."""
import argparse
import json
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'scripts'),str(ROOT/'tests')]
from test_identity_entry_dispatch_startup import prepare_only


def main(argv=None):
    parser=argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument('--output-root',required=True)
    parser.add_argument('--entry-script',required=True)
    args=parser.parse_args(argv)
    result=prepare_only(args.output_root,entry_script=args.entry_script)
    print(json.dumps(dict(state='SYNTHETIC_PREPARATION_ONLY',manifest=str(Path(result['output_root'])/'PREPARATION-MANIFEST.json'),
        formal_identity=False,servers_created=0,task_start_performed=False)))
    return 0


if __name__=='__main__':raise SystemExit(main())
