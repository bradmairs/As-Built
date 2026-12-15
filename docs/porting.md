# Porting an Engineering Archive change to As-Built

The web app comes first: features land in the Engineering Archive (server and web UI) and are released there. Each
release opens a **"Port Engineering Archive x.y.z"** issue here. Close the gap like this.

## 1. Find what changed

Read the issue's release notes, then the diff of that release in the Engineering Archive
(`https://github.com/bradmairs/Engineering-Archive/compare/v<previous>...v<x.y.z>`), mainly:

- `backend/src/routes/*.ts`: new or changed endpoints, fields, permissions (`requireAdmin`, viewer write block).
- `frontend/src/api/types.ts` and `client.ts`: the shapes and calls the web app uses. These map one-to-one onto
  `AsBuilt/Core/Models.swift` and `AsBuilt/Core/Endpoints.swift`.
- `frontend/src/pages/*.tsx`: what the user can now do.

Decide per change: **API only** (models/endpoints), **feature** (new screens or actions), **nothing native** (server
internals, web styling), or **web-only** (say why in PARITY.md).

## 2. Port it

- **API first.** Add or change fields in `Models.swift` (optional unless always sent) and an endpoint function in
  `Endpoints.swift` named after the web client's. Add a fixture to `Tests/ModelTests.swift` from a real response.
- **Design it natively, don't copy the page.** Typical translations:
  - a web table or grid → `List`/`LazyVGrid` with `NavigationLink`s, swipe actions on iPhone, a context menu on Mac;
  - a modal form → a `.sheet` with a `Form`;
  - a file input → `PhotosPicker`, the camera (`CameraPicker`) or `.fileImporter`;
  - a download link → `FilePreviewButton` (Quick Look + share sheet);
  - Leaflet → MapKit (`Map`, `Marker`, `Annotation`);
  - charts → Swift Charts;
  - bulk-select toolbars → `EditMode`/selection on iPhone/iPad, multi-select with ⌘-click on Mac.
- **Respect roles.** Hide actions viewers can't do (`model.isAdmin`), as the server will refuse them anyway.
- **All three platforms.** Check the iPhone (compact), iPad (split view) and Mac layouts; use `#if os(...)` for the
  differences (`inlineTitle()`, keyboard types, camera).
- **Refresh.** After changing something call `model.changed()`, so other lists reload.

## 3. Close the loop

1. Update [PARITY.md](../PARITY.md).
2. `scripts/upstream.sh <x.y.z>`: As-Built now covers that release.
3. `scripts/bump-version.sh feature` (or `fix` if it was API-only), fill in the notes, open the pull request.
4. CI's Build job compiles both apps and runs the tests on a Mac; merge when green. The Upstream workflow then closes the
   issue.

If a release needs several native features, port them in separate pull requests and move `UPSTREAM_VERSION` with the last.
