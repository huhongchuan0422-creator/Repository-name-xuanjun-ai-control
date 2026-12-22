#!/usr/bin/bash
set -eu
test "$(df -B1 --output=avail /|tail -1)" -gt 750000000