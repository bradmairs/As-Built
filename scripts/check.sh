#!/usr/bin/env bash
# The quick checks every pull request must pass, on Linux or a Mac: the version and its release notes, and no
# committed .xcodeproj, and What's New up to date with the release notes. Run before every push, and by Xcode Cloud on pull requests (ci_scripts/ci_post_clone.sh).
set -euo pipefail
cd "$(dirname "$0")/.."

v="$(tr -d '[:space:]' < VERSION)"
echo "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "VERSION isn't Section.Feature.Fix: $v"; exit 1; }
[ -s "docs/releases/$v.md" ] || { echo "docs/releases/$v.md is missing: run scripts/bump-version.sh"; exit 1; }
grep -q "MARKETING_VERSION: \"$v\"" project.yml || { echo "project.yml's MARKETING_VERSION isn't $v"; exit 1; }
grep -q '^## Engineering Archive' "docs/releases/$v.md" || { echo "docs/releases/$v.md needs an '## Engineering Archive' section (which upstream release it matches)"; exit 1; }
if git ls-files | grep -q '\.xcodeproj/'; then echo "Never commit an .xcodeproj"; exit 1; fi
python3 scripts/build-whats-new.py --check
python3 scripts/check-grid-links.py
echo "Checks passed for As-Built $v."
