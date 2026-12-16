#!/usr/bin/bash
set -eu
if ! command -v chromium >/dev/null && ! command -v chromium-browser >/dev/null && ! command -v google-chrome >/dev/null; then
  exit 31
fi
if ! systemctl is-active --quiet xj-v5-douyin-reference-source.socket; then
  exit 32
fi
