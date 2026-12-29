#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
"""Read public site location declarations only. No requests, config edits or reloads."""
from pathlib import Path
import re
def inspect():
    file=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
    if not file.is_file():return 211
    resolved=file.resolve(strict=True)
    if Path('/etc/nginx') not in resolved.parents or resolved.suffix!='.conf':return 212
    if resolved.stat().st_size>16000000:return 213
    if resolved.stat().st_uid!=0 or resolved.stat().st_mode&0o022:return 214
    file=resolved
    def clean(path):
        return re.sub(r'(?m)#.*$','',path.read_text(encoding='utf8'))
    data=clean(file)
    def blocks(text):
        for m in re.finditer(r'(?m)^\s*server\s*\{',text):
            depth=1
            for j in range(m.end(),len(text)):
                depth+=(text[j]=='{')-(text[j]=='}')
                if not depth:
                    yield text[m.end():j]
                    break
    candidates=[]
    for block in blocks(data):
        hosts=re.findall(r'(?m)^\s*server_name\s+([^;]+);',block)
        if any('xuanjunai.xin' in x.split() for x in hosts) and re.search(r'\blisten\s+[^;]*443\b',block):
            candidates.append(block)
    if len(candidates)!=1:return 215 if not candidates else 216
    cfg=candidates[0]
    seen=set()
    for part in re.findall(r'(?m)^\s*include\s+([^;]+);',cfg):
        p=Path(part.strip())
        if (p.name.endswith('locations.conf') and p.is_absolute() and Path('/etc/nginx') in p.parents
                and p.resolve()==p and p.is_file() and p.stat().st_size<16000000 and p not in seen):
            seen.add(p)
            cfg+='\n'+clean(p)
    def location(route):
        return bool(re.search(r'\blocation\s*=\s*'+re.escape(route)+r'\s*\{',cfg))
    result=sum(1<<i for i,path in enumerate(('/integrations/tiktok/status','/integrations/x/status',
        '/integrations/x/oauth/start','/integrations/x/oauth/callback')) if location(path))
    if re.search(r'\blocation\s+(?:\^~\s+)?/integrations/(?:x/?)?\s*\{',cfg):result|=16
    if re.search(r'\blocation\s+/\s*\{\s*return\s+404\s*;\s*\}',cfg):result|=32
    if re.search(r'\bserver_name\s+[^;]*\bwww\.xuanjunai\.xin(?:\s|;)',candidates[0]):result|=64
    if data!=clean(file):return 203
    return 32+result
try:
    verdict=inspect()
except Exception:
    verdict=204
raise SystemExit(verdict)
PY
