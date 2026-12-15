#!/usr/bin/env bash
# The link with the Engineering Archive (the web app As-Built follows). Lists Engineering Archive releases newer than
# UPSTREAM_VERSION, and opens a "Port Engineering Archive x.y.z" issue here for each one that hasn't got one, carrying
# its release notes (their "## As-Built" section says what the native apps need). Run it at the start of a session
# here, and after every Engineering Archive release (its sessions run it too). Needs `gh`. Safe to run again.
#
#   scripts/upstream-check.sh            # open the missing issues
#   scripts/upstream-check.sh --dry-run  # only list them
set -euo pipefail
cd "$(dirname "$0")/.."

upstream="${EA_REPO:-bradmairs/engineering-archive}"
here="${ASBUILT_REPO:-bradmairs/As-Built}"
have="$(tr -d '[:space:]' < UPSTREAM_VERSION)"
dry="${1:-}"

newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]; }

open_titles="$(gh api "repos/$here/issues?state=all&per_page=100" --jq '.[].title')"
gh api "repos/$upstream/releases?per_page=50" --jq '.[] | select(.draft == false) | .tag_name' | sed 's/^v//' | sort -V |
while read -r v; do
  newer "$v" "$have" || continue
  title="Port Engineering Archive $v"
  if grep -qxF "$title" <<< "$open_titles"; then echo "Already listed: $title"; continue; fi
  if [ "$dry" = "--dry-run" ]; then echo "Would open: $title"; continue; fi
  notes="$(gh api "repos/$upstream/releases/tags/v$v" --jq .body)"
  body="$(printf 'Engineering Archive %s is out. Bring what it changed into As-Built (docs/porting.md), then set UPSTREAM_VERSION to %s.\n\nAs-Built has no server: port each feature to run on the device (AsBuiltKit for the rules, the app for the screens), or note why it has no native equivalent.\n\n---\n\n%s\n' "$v" "$v" "$notes")"
  gh api "repos/$here/issues" -f title="$title" -f body="$body" -f 'labels[]=upstream' --jq '"Opened #" + (.number|tostring) + ": " + .title'
done
