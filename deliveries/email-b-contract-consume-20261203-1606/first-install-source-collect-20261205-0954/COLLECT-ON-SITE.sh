OUT=$(mktemp -d /var/tmp/crm-source-diff.XXXXXXXX)
python3 -B ./target_source_delta.py collect --source /var/lib/email-crm-installation-d38cbb2c-20261130-0105/customer-center --baseline-manifest ./BASELINE-775-MANIFEST.json --out "$OUT/SHANGHAI-MANIFEST-SOURCE-DELTA.tar.gz"
