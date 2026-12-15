#!/usr/bin/env bash
# Bump As-Built's version (docs/releases.md). Section.Feature.Fix, the same rule as the Engineering Archive:
#   scripts/bump-version.sh fix       # a fix or minor change                       1.2.1 -> 1.2.2
#   scripts/bump-version.sh feature   # a new feature, or a ported web feature      1.2.1 -> 1.3.0
#   scripts/bump-version.sh section   # a significant new section                   1.2.1 -> 2.0.0
# Writes VERSION and project.yml's MARKETING_VERSION, and starts docs/releases/<version>.md.
set -euo pipefail
cd "$(dirname "$0")/.."
current="$(tr -d '[:space:]' < VERSION)"
IFS=. read -r s f x <<< "$current"
case "${1:-}" in
  fix|patch) x=$((x + 1)) ;;
  feature|minor) f=$((f + 1)); x=0 ;;
  section|major) s=$((s + 1)); f=0; x=0 ;;
  *) echo "usage: scripts/bump-version.sh fix|feature|section" >&2; exit 1 ;;
esac
next="$s.$f.$x"
echo "$next" > VERSION
sed -i.bak -E "s/MARKETING_VERSION: \"[0-9.]+\"/MARKETING_VERSION: \"$next\"/" project.yml && rm project.yml.bak
notes="docs/releases/$next.md"
upstream="$(tr -d '[:space:]' < UPSTREAM_VERSION)"
[ -f "$notes" ] || printf '# As-Built %s\n\nMatches Engineering Archive %s.\n\n- \n' "$next" "$upstream" > "$notes"
echo "As-Built $current -> $next (fill in $notes)"
