#!/usr/bin/env bash
# AsBuiltKit's tests: with Swift where there is one (a Mac, Xcode Cloud), else in Swift's Linux container (cloud
# sessions, which have Docker but no Swift), as SETSTRA does. Arguments go to `swift test`, e.g. --filter TitleBlock.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
if command -v swift >/dev/null; then
  exec swift test --package-path Packages/AsBuiltKit "$@"
fi
if ! docker info >/dev/null 2>&1; then
  (dockerd >/tmp/dockerd.log 2>&1 &)
  for _ in $(seq 1 20); do docker info >/dev/null 2>&1 && break; sleep 1; done
fi
rm -rf /tmp/asbuiltkit-build  # always build fresh: incremental builds here can crash after a struct changes
mkdir -p /tmp/asbuiltkit-build
# Not UTC, like Xcode Cloud's Macs, so a date shown in the device's time zone is tested too.
exec docker run --rm -e TZ=America/Los_Angeles -v "$PWD:/repo:ro" -v /tmp/asbuiltkit-build:/build -w /repo/Packages/AsBuiltKit swift:6.0-noble \
  swift test --scratch-path /build "$@"
