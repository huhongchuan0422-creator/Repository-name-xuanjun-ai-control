#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import re,subprocess,pathlib,json
p=pathlib.Path('/var/www/wenwenwenyiyiyi.work')
if (p/'current').resolve()!=p/'releases/pr122-orbit21-e0ea8925-r2': raise SystemExit(51)
ng=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,check=True,text=True).stdout
target='/api/public/task-center/overview/v1'
if target in ng or (p/'current/public'/target[1:]).exists(): raise SystemExit(52)
if 'location = /global-orbit/' not in ng: raise SystemExit(53)
units=subprocess.run(['/usr/bin/systemctl','list-unit-files','--no-pager','--no-legend'],capture_output=True,text=True,check=True).stdout
names=[x.split()[0] for x in units.splitlines() if x.strip()]
if any(re.search(r'(project|customer|order|contract|authority).*(export|snapshot|canonical)|(canonical|export).*(project|customer|order|contract|authority)',n,re.I) for n in names): raise SystemExit(54)
if any(re.search(r'orbit.*(api|snapshot|overview)|task-center.*overview',n,re.I) for n in names):raise SystemExit(55)
PY
