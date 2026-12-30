#!/bin/bash
set -eu
# Verify local registered server certificate for the single TCP 28444 cloud rule review.
/usr/bin/openssl x509 -in /var/lib/xj-model-intake-pki/sh-scope-server-v1/server.crt -noout -checkend 300 >/dev/null
