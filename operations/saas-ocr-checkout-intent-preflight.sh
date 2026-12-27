#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,subprocess,tempfile
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest={x['path']:x for x in json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
edits={
'scripts/pr122_customer_http.py': [("for key in ('geo','video-studio','chapter-editor','speech-to-text','meeting'):", "for key in ('geo','video-studio','chapter-editor','speech-to-text','meeting','document-ocr'):")],
'deploy/pr122-customer-center/ui/app.js': [
    ('^#saas-buy=(geo|chapter-editor|video-studio|speech-to-text|meeting)$','^#saas-buy=(geo|chapter-editor|video-studio|speech-to-text|meeting|document-ocr)$'),
    ("'speech-to-text':'语音转文字','meeting':'会议纪要'}","'speech-to-text':'语音转文字','meeting':'会议纪要','document-ocr':'图片文字识别'}")]}
for path,changes in edits.items():
    raw=(root/path).read_bytes()
    assert hashlib.sha256(raw).hexdigest()==manifest[path]['sha256']
    data=raw.decode()
    for a,b in changes:
        assert data.count(a)==1
        data=data.replace(a,b,1)
    reversed_data=data
    for a,b in reversed(changes):
        assert reversed_data.count(b)==1
        reversed_data=reversed_data.replace(b,a,1)
    assert reversed_data.encode()==raw
    if path.endswith('.py'):compile(data,path,'exec')
    else:
        with tempfile.NamedTemporaryFile(suffix='.js') as probe:
            probe.write(data.encode());probe.flush()
            subprocess.run(['node','--check',probe.name],check=True,capture_output=True,timeout=10)
PY
