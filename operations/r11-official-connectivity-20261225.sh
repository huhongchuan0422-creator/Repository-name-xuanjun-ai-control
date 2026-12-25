#!/bin/bash
set -eu
exec /usr/bin/python3 -IB - <<'PY'
# One ordinary HTTPS GET per official host, no login, no cookies,
# no proxy, no certificate exception, no request to any alternate origin.
import urllib.request, urllib.error, ssl
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None
opener=urllib.request.build_opener(urllib.request.ProxyHandler({}),NoRedirect(),urllib.request.HTTPSHandler(context=ssl.create_default_context()))
def check(url):
    try:
        request=urllib.request.Request(url,headers={"User-Agent":"Xuanjun-Connectivity-Check/1.0","Accept":"text/html"})
        with opener.open(request,timeout=8) as response:
            body=response.read(32768)
            if response.status==200 and b"geobl" not in body.lower() and b"403 forbidden" not in body.lower() and (b"<html" in body.lower() or b"<!doctype html" in body.lower()): return 0
            return 6
    except urllib.error.HTTPError as response:
        body=response.read(8192)
        if response.code==403 and b"geobl" in body.lower(): return 1
        if response.code==403: return 2
        if 300<=response.code<400: return 3
        return 4
    except (OSError,urllib.error.URLError,ssl.SSLError,TimeoutError):
        return 5
home=check("https://www.ccopyright.com.cn/")
registration=check("https://register.ccopyright.com.cn/registration.html")
# Exit 0 only if both HTML pages are reachable. Otherwise encode results.
raise SystemExit(0 if home==0 and registration==0 else 20+home*8+registration)
PY
