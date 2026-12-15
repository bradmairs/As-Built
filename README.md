# As-Built

Native **iPhone, iPad and Mac** apps for the [Siris Engineering Archive](https://github.com/bradmairs/Engineering-Archive):
site photos, videos, files, drawings and assets from your own self-hosted archive, with the camera, Photos, Quick Look,
Maps and Files built in.

**Version 1.1.0** ([release notes](docs/releases/1.1.0.md)), matching **Engineering Archive 2.4.1**
([`UPSTREAM_VERSION`](UPSTREAM_VERSION)). What the native apps do, and what is still web-only: [PARITY.md](PARITY.md).

## How it works

As-Built is a client. It signs in to an Engineering Archive server you already run (Docker on your NAS), with the same
username, password and two-factor code as the web app, and uses the same REST API (`/api/...`) and session cookie, so
nothing changes on the server and both stay in step. Roles carry over: viewers browse; admins can also upload, review,
assign, tag, rename and trash.

- **SwiftUI**, one code base for all three platforms (`AsBuilt/`), iOS/iPadOS 17 and macOS 14 or newer.
- `AsBuilt/Core`: models (mirroring the web app's `frontend/src/api/types.ts`), the API client and endpoints (mirroring
  `frontend/src/api/client.ts`), sign-in state, image cache, location.
- `AsBuilt/Features`: one file per area: Dashboard, Gallery & Review, photo/video detail, Map, Assets, Files, Drawings,
  Search, Upload (camera, Photos, documents) and Account.
- `Tests/`: decoding tests against real response shapes, run on every pull request.

## Build and run

You need a Mac with Xcode 16 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (the project file is generated, not
committed):

```sh
brew install xcodegen
xcodegen            # writes AsBuilt.xcodeproj from project.yml
open AsBuilt.xcodeproj
```

Pick the **AsBuilt-iOS** scheme for iPhone/iPad (a simulator, or your device after choosing your team under Signing &
Capabilities) or **AsBuilt-macOS** for the Mac, and Run. On first launch enter your server's address (for example
`nas.local:8080`, `http://10.0.0.5:8080` or `https://archive.example.com`) and sign in.

Plain `http://` on your own network is allowed (App Transport Security's arbitrary-loads exception), because a self-hosted
archive often has no certificate. Over the internet, put it behind HTTPS.

## Shipping to the App Store / TestFlight

CI builds unsigned. Shipping follows SETSTRA: the bundle ID is `com.bradmairs.asbuilt` (iPhone, iPad and Mac share it,
so one purchase covers all three) and the team is set in `project.yml`. Until Xcode Cloud is set up (ROADMAP.md), on
a Mac: `xcodegen`, then in Xcode **Product → Archive** for each scheme and **Distribute App → App Store Connect**. The
first archive with automatic signing registers the App ID. App Review needs a demo server and login in the review notes,
since the app does nothing without a server.

Free and Pro, and what comes next: [ROADMAP.md](ROADMAP.md). Logo concepts: [docs/brand](docs/brand/README.md).

## Kept in step with the Engineering Archive

Every Engineering Archive release opens a **"Port Engineering Archive x.y.z"** issue here (the
[Upstream workflow](.github/workflows/upstream.yml), hourly), with the release notes and a checklist. Porting a web change can
take extra work: a web page becomes native screens, gestures and system features, not a copy. How to do it:
[docs/porting.md](docs/porting.md).

## Versions

Section.Feature.Fix, as in the Engineering Archive, SirisOS and SirisAI: `scripts/bump-version.sh fix|feature|section`.
Merging a `VERSION` change tags it and publishes the release. See [docs/releases.md](docs/releases.md).
