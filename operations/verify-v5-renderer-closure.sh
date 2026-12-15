#!/usr/bin/bash
set -euo pipefail
base=/opt/xj-video-settings/video-render-parts-611b666d
test "$(/usr/bin/id -u)" = 0
test -r "$base/registration-siliconflow-customer.cjs"
test -r "$base/reference-edit-plan.cjs"
test -r "$base/siliconflow-customer-audio.cjs"
grep -Fq 'makeReferenceRenderer' "$base/registration-siliconflow-customer.cjs"
grep -Fq 'normalizeSpeechWav' "$base/siliconflow-customer-audio.cjs"
test -x /usr/bin/node-22
