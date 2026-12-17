#!/usr/bin/env bash
# Turns the iOS widgets (and the App Group they share with the app) on or off in project.yml.
# They're off until their App ID and App Group are registered, because Xcode Cloud can't register them and the
# TestFlight export fails without them (docs/xcode-cloud.md, step 7). Usage: scripts/widgets.sh on|off|status
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
case "${1:-status}" in
  on) sed -i.bak -E 's/^( *)# WIDGETS /\1/' project.yml ;;
  off)
    if grep -q '# WIDGETS ' project.yml; then echo "Widgets: already off"; exit 0; fi
    # The app's dependency on the widget, and the first App Group line (the app's); the widget's own stays.
    awk '!done_dep && /^ *- target: AsBuiltWidgets$/ { sub(/- target/, "# WIDGETS - target"); done_dep = 1 }
         !done_grp && /^ *com\.apple\.security\.application-groups: \[group\.com\.bradmairs\.asbuilt\]$/ {
           sub(/com\.apple/, "# WIDGETS com.apple"); done_grp = 1 }
         { print }' project.yml > project.yml.tmp && mv project.yml.tmp project.yml
    ;;
  status) ;;
  *) echo "usage: scripts/widgets.sh on|off|status" >&2; exit 2 ;;
esac
rm -f project.yml.bak
if grep -q '# WIDGETS ' project.yml; then echo "Widgets: off (not in the iOS app)"; else echo "Widgets: on (in the iOS app)"; fi
