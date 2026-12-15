#!/usr/bin/env bash
# Bump the version (Section.Feature.Fix), the same as SETSTRA: fix +0.0.1, feature +0.1.0, section +1.0.0.
# As-Built stays on 0.x until it's on the App Store: don't use `section` before then.
# Updates VERSION, project.yml's MARKETING_VERSION and build number, and starts docs/releases/<version>.md.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
kind="${1:-}"
IFS=. read -r major minor patch < VERSION
case "$kind" in
  fix) patch=$((patch + 1)) ;;
  feature) minor=$((minor + 1)); patch=0 ;;
  section) major=$((major + 1)); minor=0; patch=0 ;;
  *) echo "usage: scripts/bump-version.sh fix|feature|section" >&2; exit 2 ;;
esac
new="$major.$minor.$patch"
old="$(tr -d '[:space:]' < VERSION)"
echo "$new" > VERSION
build="$(sed -n 's/^ *CURRENT_PROJECT_VERSION: "\([0-9]*\)"/\1/p' project.yml)"
sed -i.bak -e "s/MARKETING_VERSION: \"$old\"/MARKETING_VERSION: \"$new\"/" \
  -e "s/CURRENT_PROJECT_VERSION: \"$build\"/CURRENT_PROJECT_VERSION: \"$((build + 1))\"/" project.yml
rm -f project.yml.bak
upstream="$(tr -d '[:space:]' < UPSTREAM_VERSION)"
mkdir -p docs/releases
[ -f "docs/releases/$new.md" ] || printf '# As-Built %s\n\n- \n\n## Engineering Archive\n\nMatches Engineering Archive %s.\n' "$new" "$upstream" > "docs/releases/$new.md"
echo "As-Built $old -> $new (fill in docs/releases/$new.md)"
