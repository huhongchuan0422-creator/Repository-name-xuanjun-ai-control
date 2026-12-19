#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,os
from pathlib import Path
urls=[
 "https://xuanjunai.xin/en/about/brand-platform",
 "https://xuanjunai.xin/en/capabilities/content-planning-review",
 "https://xuanjunai.xin/en/capabilities/novel-production/review",
 "https://xuanjunai.xin/en/capabilities/novel-production/review/local-edit",
 "https://xuanjunai.xin/en/capabilities/periodic-report-alerts",
 "https://xuanjunai.xin/en/capabilities/platform-connection",
 "https://xuanjunai.xin/en/projects/geo-growth/",
 "https://xuanjunai.xin/zh-cn/about/brand-platform",
 "https://xuanjunai.xin/zh-cn/capabilities/content-planning-review",
 "https://xuanjunai.xin/zh-cn/capabilities/novel-production/review",
 "https://xuanjunai.xin/zh-cn/capabilities/novel-production/review/local-edit",
 "https://xuanjunai.xin/zh-cn/capabilities/periodic-report-alerts",
 "https://xuanjunai.xin/zh-cn/capabilities/platform-connection",
 "https://xuanjunai.xin/zh-cn/projects/geo-growth/"
]
p=Path('/var/lib/xj-geo-indexnow/first14.json')
if not (p.is_file() and p.resolve()==p and p.stat().st_uid==0 and p.stat().st_mode&0o077==0 and p.stat().st_size<2048):raise SystemExit(11)
row=json.loads(p.read_bytes())
if row.get('count')!=14 or row.get('urls_sha256')!=hashlib.sha256('\n'.join(urls).encode()).hexdigest():raise SystemExit(12)
if row.get('http')==202 and row.get('state')=='KEY_CHECK_PENDING':raise SystemExit(42)
if row.get('http')!=200 or row.get('state')!='RECEIVED':raise SystemExit(43)
PY
