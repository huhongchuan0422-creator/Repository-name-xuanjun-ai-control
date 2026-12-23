#!/bin/bash
set -eu
cd /usr/local/lib/xuanjun-customer-center
test "$(sha256sum 'scripts/enterprise_inference.py' | cut -d ' ' -f 1)" = 'ff31be206983432be6e9117994e38825ea00bf522932a0da7d1d8e0d10df91ac' || exit 31
test "$(sha256sum 'scripts/enterprise_models.py' | cut -d ' ' -f 1)" = 'a50b7ff0955ba09948f4f2b0571c3d754bd821cadb59cf5f3059a5ad7f5d855d' || exit 32
test "$(sha256sum 'deploy/pr122-customer-center/ui/management/app.js' | cut -d ' ' -f 1)" = '56005da3070fcf18a451caeb22a21a69623283fe2bfb8087da7387270f7d5ed3' || exit 33
