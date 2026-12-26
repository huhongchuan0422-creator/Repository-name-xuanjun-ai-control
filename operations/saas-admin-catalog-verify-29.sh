#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from json import loads
root=Path('/usr/local/lib/xuanjun-customer-center')
path='deploy/pr122-customer-center/ui/management/app.js'
rows={r['path']:r for r in loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
script=(root/path).read_bytes()
assert sha256(script).hexdigest()==rows[path]['sha256']
prefix=b'/*modules*/'
suffix=b'/*endModules*/'
assert script.count(prefix)==script.count(suffix)==1
definitions=loads(script.split(prefix)[1].split(suffix)[0])
keys={item['key'] for item in definitions}
assert len(keys)==len(definitions)
expected=set(["account-access","ad-slots","admin-framework","approval-task-routing","asset-library","channel-publish","channel-report","chapter-editor","comment-inbox","community-merchant","content-planning-review","copyright","customer-consulting-followup","document-dates","document-ocr","geo","meeting","member-roles","merchant-onboarding","outline-writing","patent-research","periodic-report-alerts","project-progress","scheduled-jobs","speech-to-text","trademark","video-studio","voice-orders","voiceover"])
assert expected <= keys
assert keys-expected <= {'parallel-translation','shot-analysis','subtitle-editor'}
PY
