#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import json,subprocess,urllib.request,urllib.parse
pid=int(subprocess.check_output(['systemctl','show','nhww.service','-p','MainPID','--value'],text=True))
env=dict(item.split(b'=',1) for item in Path(f'/proc/{pid}/environ').read_bytes().split(b'\0') if b'=' in item)
appid=env.get(b'NC_WECHAT_APP_ID',b'').decode()
secret_path=env.get(b'NC_WECHAT_APP_SECRET_FILE',b'').decode()
if not appid or not secret_path:raise SystemExit(151)
def call(path,data=None):
 request=urllib.request.Request('https://api.weixin.qq.com'+path,data=None if data is None else json.dumps(data).encode(),headers={'Content-Type':'application/json'})
 with urllib.request.urlopen(request,timeout=8) as result:return json.load(result)
try:
 token=call('/cgi-bin/stable_token',{'appid':appid,'secret':Path(secret_path).read_text().strip(),'grant_type':'client_credential','force_refresh':False}).get('access_token')
 if not token:raise SystemExit(152)
 result=call('/cgi-bin/template/get_all_private_template?'+urllib.parse.urlencode({'access_token':token}))
except (OSError,ValueError):raise SystemExit(153)
rows=result.get('template_list')
if not isinstance(rows,list):raise SystemExit(154)
todo=[row for row in rows if row.get('title')=='工单待处理通知']
parent=[row for row in rows if row.get('title')=='意见反馈处理通知']
closed=[row for row in rows if any(word in row.get('title','') for word in ('抄送','办结','办理完成','处理完成'))]
if not todo or not parent:raise SystemExit(155)
if closed:raise SystemExit(156)
if any(any(k in row for k in ('enum_values','keyword_name_list','const_values','keywords')) for row in todo):raise SystemExit(157)
raise SystemExit(158)
PY
