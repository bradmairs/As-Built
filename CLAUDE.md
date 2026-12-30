# Working on As-Built

As-Built is the Siris Engineering Archive (`bradmairs/Engineering-Archive`, a self-hosted web app) rebuilt as
**server-free** native apps for iPhone, iPad and Mac, for the App Store, the way SETSTRA was built from SirisGym. Read
[README.md](README.md), [ROADMAP.md](ROADMAP.md) and [PARITY.md](PARITY.md) first.

**No server (Brad's decision, 2026-12-15).** The archive lives on the person's devices in SwiftData and syncs through
their own private iCloud database. There is no As-Built account, no backend, and As-Built doesn't talk to an
Engineering Archive server. Everything the web app's server does (metadata, thumbnails, OCR, asset matching, drawing
sets, search) is done on the device.

## Keep in step with the Engineering Archive (Brad's standing instruction)

Every feature and change in the Engineering Archive is also built into As-Built:

- `scripts/upstream-check.sh` opens a **"Port Engineering Archive x.y.z"** issue here (label `upstream`) for each
  Engineering Archive release newer than `UPSTREAM_VERSION`, with its release notes. Run it at the start of a session;
  the Engineering Archive's sessions run it after each release too. Work through open `upstream` issues oldest first.
- To port one: read the release's diff there (attach it in a cloud session: owner `bradmairs`, repo
  `Engineering-Archive`), then follow [docs/porting.md](docs/porting.md). Server logic becomes AsBuiltKit code, with the
  server's tests as the expected values; a web page becomes native screens, not a copy.
- Then update [PARITY.md](PARITY.md), set `UPSTREAM_VERSION`, say which release it matches in the release notes'
  `## Engineering Archive` section, and close the issue from the pull request ("Closes #n").
- If something can't exist without a server (sign-in, 2FA, users and roles, API keys), say so in PARITY.md rather than
  leaving it out silently.

## Versions and shipping (the SETSTRA route)

- **Stay on 0.x until Brad says As-Built is out on the App Store**: never `section` to 1.0 before then.
- **Bump the version in every pull request:** `scripts/bump-version.sh fix|feature|section` (Section.Feature.Fix). It
  updates `VERSION`, `project.yml`'s `MARKETING_VERSION` and build number, and starts `docs/releases/<version>.md`.
  Fill in the release notes: what changed, in plain words, and the `## Engineering Archive` section.
- **Merge automatically:** run `scripts/check.sh` and `scripts/test-kit.sh`, push, open the PR, wait for the compile
  check to go green, and squash-merge it without asking. **Never merge red, or unchecked.** The check is Xcode Cloud's
  "Pull Requests" workflow ([docs/xcode-cloud.md](docs/xcode-cloud.md)). It runs for a pull request into any branch, so
  stacked ones too. Merge a stack one at a time: after changing a pull request's base, wait for its own check to finish.
  No check yet is not green.
- **After a merge to `main`, see that "Release to TestFlight" ran on that commit and passed.** Several merges close
  together can leave the last one unbuilt; then ask for a build of `main` (Xcode → Report navigator → Cloud → Start Build).
- **After merging a `VERSION` change**, the version is tagged and released with `scripts/release.sh`. Cloud sessions
  can't create tags or releases, so tell Brad to run it on his Mac (`git pull && scripts/release.sh`).
- **No GitHub Actions.** Don't add workflows.
- Merging to `main` starts Xcode Cloud, which builds and sends the app to TestFlight. App Store
  submissions are Brad's, by hand.

## Building

- Cloud sessions run on Linux, with no Xcode. **Xcode Cloud is the compiler.** `scripts/test-kit.sh` runs AsBuiltKit's
  tests here in Swift's Linux container (Docker); the app targets only build on a Mac.
- **Keep logic in `Packages/AsBuiltKit` (`AsBuiltCore`), tested, and the app thin** (SwiftUI, SwiftData, ImageIO,
  AVFoundation, Vision, PDFKit, MapKit). AsBuiltKit imports Foundation only.
- **Swift 5 language mode.** iOS 18 and macOS 15.
- **`project.yml` is the project. Never commit an `.xcodeproj`.** Bundle ID `com.bradmairs.asbuilt` (one ID for
  iPhone, iPad and Mac: universal purchase), iCloud container `iCloud.com.bradmairs.asbuilt`. They never change.
- SwiftData records are CloudKit-ready: every property has a default, nothing is unique, no relationships. Records
  hold AsBuiltCore values as JSON (`Store.swift`); add fields with defaults, never rename them.

## Product rules

- **Server-free.** No server, no account, no third-party SDKs (analytics, crash reporting, purchases): privacy label
  "Data Not Collected". StoreKit 2 directly, when Pro arrives.
- **The free app is the whole archive.** Pro adds field and power features on top (ROADMAP.md); never put someone's
  own data behind Pro.
- **As-Built Assistant is bring-your-own** (Pro; its mark is `TypeSymbol.assistant`, never stars): the person's own Claude, ChatGPT or Ollama, called from the device with
  their key (Keychain, this device only). Nothing is sent before they agree to exactly what's sent, and only when they
  ask, except describing and tagging new photos, which is off until they turn it on. AI proposes; the person accepts. Guidance, not engineering sign-off.
- **Rules decide.** Asset matching, revisions, search and title-block reading are tested rules in AsBuiltKit.
- The name is **As-Built** wherever people see it; code keeps `AsBuilt`.

## Siris: record what you build (Brad's standing instruction)

Siris is Brad's second brain, the private repo `bradmairs/Siris-Second-Brain`. When a session here builds, changes or
retires a feature, record it before finishing, without being asked: follow `plugins/siris-brain/skills/learn/SKILL.md`
in that repo (in a cloud session attach it first, push access), write through `tools/brain.py learn`, never by editing
notes directly, then commit and push. Add to the note **"As-Built"** (a dated update, not a duplicate). Never write
secrets. End your reply with one line, e.g. `🧠 Siris learned: [[As-Built]] (updated)`.

## Code layout

- `Packages/AsBuiltKit/Sources/AsBuiltCore`: the records (`Models.swift`), the archive and its rules (`Archive.swift`:
  matching, tree, search, duplicates, trash, revisions), `Dashboard`, `TitleBlock`, `CSV`, `Files`, `Geo`, `Demo`.
  Tests in `Tests/AsBuiltCoreTests`.
- `AsBuilt/Core`: `Store` (SwiftData + iCloud), `Importer` (metadata, thumbnails, checksums, OCR, drawing sets),
  `DemoArt`, `Locator`, `Formatting`; Pro: `ProStore` (StoreKit 2, SETSTRA's), `Keychain`, `AssistantModel`,
  `FolderWatcher` (Mac); `SystemIntegration` (writes the widgets' glance to the App Group, indexes Spotlight).
- Pro's rules are in AsBuiltKit too: `Pro` (products, features), `Assistant` (providers, settings, consent, the HTTPS
  each takes), `AssistantContext` (what's sent for a question or a report, and reply links), `FolderWatch`.
- 0.3's rules in AsBuiltKit: `Glance` (what the widgets show), `RecordLink` (`asbuilt://kind/id`, also Spotlight's
  identifiers), `SpotlightEntry`.
- `AsBuilt/App`, `AsBuilt/Features`: the screens, one file per area. `#if os(iOS)` / `#if os(macOS)` for differences.
  `Navigator` (RootView.swift) holds the section and the opened record, for links, Spotlight and the Mac's Go menu.
  `AppCommands` (AsBuiltApp.swift) is the Mac's menus. What's New reads `Resources/WhatsNew.json`, which
  `scripts/build-whats-new.py` makes from docs/releases (check.sh fails if it's out of date).
  Give what people can see a picture: end its bullet with `<!-- art: name -->`, and draw it in `WhatsNewArt.swift` or add
  a screenshot of sample data (never a person's own archive) to the asset catalog as `whatsnew-name`.
- 0.4: `RecordWindow` (a record's own window, by `RecordLink`; `OpenInWindowButton`, `recordWindowButton`,
  `recordContextMenu`), `TourView` (first run, and Settings → About), `ScaledSquare`/`ScaledGrid` in Common (sizes
  that grow with Dynamic Type: use them, not fixed frames, for thumbnails and grids). Text goes in
  `Resources/Localizable.xcstrings`: write `Text("…")` or `String(localized:)`, never a plain String shown as is.
- 0.5: `Theme` (brand colours, `IconTile`, `Chip`, the dashboard's `Widget` cards, `archiveBackground`, `Appearance`),
  `ViewerView` (full screen, paging, download), `DossierView` + `DossierPDF` (Pro); in the kit, `Dashboard` (the
  widgets' figures), `MediaFilter` (gallery filters and saved searches) and `Dossier`. Note the two meanings of
  "widget": the dashboard's cards (`Widget` in Theme) and the Home Screen widgets (the `Widgets` extension).
- 0.6: `LocationPickerSheet` (tap the map or use where you are), `ImportAssetsButton` (Settings); in the kit,
  `Parity.swift`: `ServiceArea` (GeoJSON rings), `CSV.parse`, `Archive.importAssets`, `makeDrawingsFromFiles`,
  `Drawing.fillEmpty(from:)`, `review(files:)`; `Zip` (a stored-entry ZIP writer, streaming, ZIP64 when needed) with `exportPlan(for:)` and
  `exportPlanAll()`; `AssistantDocuments` (the AI document tools' prompts and reply cleaners; text only, consent v2).
  Views: `AssistantTools.swift` (`AssistantGate`, file, drawing and set tools), `ExportArchiveButton`. The server
  behaviour they port is in their comments.
- 0.7: `AssistantPhotos` in the kit (the photo prompt, the reply made into a caption, tags, name and asset guess,
  `Archive.keep`), `AssistantPhotosView` (`PhotoAssistantSection`, `DescribePhotosSheet`), `AssistantModel.describe`.
  Pictures have their own consent (`pictureConsent`), and only a re-drawn JPEG with no metadata is sent.
- 0.8: `Inspections.swift` in the kit (`Checklist`, `Inspection`, starting, finishing, findings, the report's text,
  `CSV.inspections`), `InspectionsView` (`InspectionsSection` on an asset, `InspectionView`, `ChecklistsView`),
  `DossierPDF.inspection`. A finished inspection never changes; everything goes through `Archive.update`/`finishInspection`.
- 0.9, the look: it follows the Engineering Archive's web design, from `Theme.swift`. Use `GlassList`/`GlassForm` for
  screens (never a bare `List`/`Form`), `.primaryPill`/`.secondaryPill` for buttons, `FilterBar` with `FilterPill`/
  `FilterMenu` for filters, `MediaCard` for photos, `TypePill` for asset types, `.glassCard()` for panels. Controls that float over content use
  `.liquidGlass(in:tint:otherwise:)` (Apple's own glass from iOS 26 and macOS 26); rows and cards don't.
- 0.10: `TypeSymbol` in the kit picks an asset type's icon from its name (`AssetType.glyph`; show it with `Image(glyph:)` or
  `Label(_:glyph:)`, never `systemImage`). The "asset." ones are ours, drawn by `docs/brand/render_type_symbols.py`.
- `Widgets` is paused in the iOS app until its App ID and App Group are registered: `scripts/widgets.sh on|off|status`
  (docs/xcode-cloud.md, step 7).
- `Widgets`: the iOS widget extension (`AsBuiltWidgets`, its own App ID `com.bradmairs.asbuilt.widgets`), sharing
  `group.com.bradmairs.asbuilt` with the app.
