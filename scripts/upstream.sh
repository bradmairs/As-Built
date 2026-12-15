#!/usr/bin/env bash
# Record that As-Built now covers an Engineering Archive release: scripts/upstream.sh 2.5.0
# Merging this closes the "Port Engineering Archive 2.5.0" issue (and any older ones) automatically.
set -euo pipefail
cd "$(dirname "$0")/.."
v="${1:-}"
echo "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "usage: scripts/upstream.sh <engineering-archive-version>" >&2; exit 1; }
echo "$v" > UPSTREAM_VERSION
echo "UPSTREAM_VERSION = $v (update PARITY.md too)"
