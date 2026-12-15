# As-Built

A **server-free engineering archive** for **iPhone, iPad and Mac**: site photos and videos filed on the assets they
show, drawings and their revisions, and the files that go with them. Built from the
[Siris Engineering Archive](https://github.com/bradmairs/Engineering-Archive) web app, the way SETSTRA was built from
SirisGym: no account, no server, and nothing collected. Your archive lives on your devices and syncs through your own
private iCloud.

**Version 0.1.0** ([release notes](docs/releases/0.1.0.md)), matching **Engineering Archive 2.4.1**
([`UPSTREAM_VERSION`](UPSTREAM_VERSION)). What it does, and what the web app has that it doesn't: [PARITY.md](PARITY.md).
Where it's going, and Free and Pro: [ROADMAP.md](ROADMAP.md). Logo concepts: [docs/brand](docs/brand/README.md).

## How it works

- **On the device:** importing a photo reads its EXIF date, camera and GPS (ImageIO), a video's length and location
  (AVFoundation), and makes a thumbnail and a SHA-256 checksum (duplicates). The place name comes from Apple's
  geocoder. PDFs and scans are read for text (PDFKit, Vision OCR), so search finds words inside them. A multi-sheet
  drawing set is split into sheets, each with its number, revision and title read from the title block.
- **Filing:** a photo goes on the nearest asset within the match radius, or the asset whose name matches its folder,
  and waits in Review for you to check (the web app's rules, in AsBuiltKit, tested).
- **Storage:** SwiftData, one thin record per asset, photo, file and drawing, and the bytes alongside. With iCloud
  on, it syncs through the person's private CloudKit database (`iCloud.com.bradmairs.asbuilt`).
- **Code:** `Packages/AsBuiltKit` (the records and every rule, Foundation only, tested on Linux and Mac), and the
  SwiftUI app in `AsBuilt/` for iOS/iPadOS 18 and macOS 15.

## Build and run

On a Mac with Xcode 16 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (the project file is generated, never
committed):

```sh
brew install xcodegen
xcodegen            # writes AsBuilt.xcodeproj from project.yml
open AsBuilt.xcodeproj
```

Run **AsBuilt-iOS** (iPhone/iPad) or **AsBuilt-macOS**. Settings → Add the demo archive fills it with sample assets,
photos and drawings. Without the iCloud capability (a personal team), it opens on the device only.

AsBuiltKit's tests: `swift test --package-path Packages/AsBuiltKit` on a Mac, or `scripts/test-kit.sh` anywhere with
Docker.

## Shipping: the SETSTRA route

Xcode Cloud compiles every pull request and sends `main` to TestFlight; there are no GitHub Actions (an interim build
check stands in until Xcode Cloud is connected). Setup: [docs/xcode-cloud.md](docs/xcode-cloud.md). Versions stay
on 0.x until the App Store release: `scripts/bump-version.sh fix|feature|section`, then `scripts/release.sh` on a Mac
after merging ([docs/releases.md](docs/releases.md)).

## Kept in step with the Engineering Archive

`scripts/upstream-check.sh` opens a **"Port Engineering Archive x.y.z"** issue here for every new Engineering Archive
release, with its release notes. Porting moves the server's work onto the device as well as the screens:
[docs/porting.md](docs/porting.md).
