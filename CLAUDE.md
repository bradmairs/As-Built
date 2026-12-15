# As-Built

Native iPhone, iPad and Mac apps (SwiftUI) for the Siris Engineering Archive (`bradmairs/Engineering-Archive`, the web
app). As-Built is a client of that app's REST API; it has no server of its own.

## Keep in step with the Engineering Archive (Brad's standing instruction)

Every feature or change in the Engineering Archive is also built into As-Built. The two are linked:

- Each Engineering Archive release opens a **"Port Engineering Archive x.y.z"** issue here (label `upstream`), with the
  release notes. Work through open `upstream` issues oldest first.
- To port one: read the release's diff in the Engineering Archive (attach it in a cloud session: owner `bradmairs`, repo
  `Engineering-Archive`), then follow [docs/porting.md](docs/porting.md). A web page is redesigned as native screens,
  not copied: use system features (camera, Photos, Quick Look, MapKit, share sheet, drag and drop, keyboard shortcuts on
  Mac) where they fit.
- Then update [PARITY.md](PARITY.md), run `scripts/upstream.sh <ea-version>`, and bump this app's version. Merging moves
  `UPSTREAM_VERSION` and closes the issue by itself.
- If something must stay web-only (admin tools, server settings), say why in PARITY.md rather than leaving it out silently.
- Never change the Engineering Archive's API from here. When the native app needs a server change, make it in the
  Engineering Archive (its own pull request, version and release), then port it.

## Versions and shipping (Brad's standing instructions)

- **Bump the version in every pull request**, Section.Feature.Fix (e.g. 1.3.0), the same rule as the Engineering
  Archive, SirisOS and SirisAI: `scripts/bump-version.sh fix` for a fix or minor change; `feature` for a new or ported
  feature; `section` only for a significant new section. Fill in the `docs/releases/<version>.md` it starts.
- Merging a `VERSION` change tags `v<version>` and publishes the GitHub release by itself.
- **Merge automatically**: open the pull request, wait for CI (Build and Version) to go green, merge it (squash), without
  being asked. Never merge red. The Build check runs on a Mac: it is the only way to compile here, so read its log when
  it fails.
- App Store/TestFlight uploads need Brad's Apple Developer signing on a Mac; CI builds unsigned. Don't claim a store
  release happened.

## Siris: record what you build (Brad's standing instruction)

Siris is Brad's second brain, the private repo `bradmairs/Siris-Second-Brain`. When a session here builds, changes or
retires a feature, record it before finishing, without being asked: follow `plugins/siris-brain/skills/learn/SKILL.md`
in that repo (in a cloud session attach it first, push access), write through `tools/brain.py learn`, never by editing
notes directly, then commit and push. Add to the note **"As-Built"** (a dated update, not a duplicate). Capture what
changed and why, the version, how to build or ship it, the settings that matter (names only), and lessons learned.
Never write secrets. End your reply with one line, e.g. `🧠 Siris learned: [[As-Built]] (updated)`.

## Code layout

- `project.yml`: XcodeGen spec (targets AsBuilt-iOS, AsBuilt-macOS, AsBuiltTests). The .xcodeproj is generated, not committed.
- `AsBuilt/Core/Models.swift` mirrors the web app's `frontend/src/api/types.ts`; `Endpoints.swift` mirrors
  `frontend/src/api/client.ts`, one function per endpoint, named the same. Keep fields optional unless the server always
  sends them, so a server change can't break decoding of a whole list.
- `AsBuilt/Features/`: one file per area. Use `#if os(iOS)` / `#if os(macOS)` for platform differences.
- `Tests/ModelTests.swift`: add a fixture for every response shape you add or change.
- `ROADMAP.md`: the release plan and the Free/Pro split. Never put a server feature behind Pro.
