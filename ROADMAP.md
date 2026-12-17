# As-Built roadmap

As-Built is the Engineering Archive rebuilt as **server-free** apps for iPhone, iPad and Mac, for the App Store, the
SETSTRA way. Each step is a release (Section.Feature.Fix), **staying on 0.x until the App Store release**, merged when
the compile check is green. Work through the open "Port Engineering Archive" issues alongside it.

## Principles

- **The whole archive is free.** Importing, filing, review, assets and types, inspections, drawings and sets, files
  with search inside, map, duplicates, trash, export and iCloud sync across your own devices. Never hold someone's
  archive hostage.
- **Pro is for the field and for teams**: site visits, markup, checklists, sharing, system integrations and an AI
  assistant. With no As-Built server, Pro has no running cost, so a lifetime unlock is sustainable.
- **Privacy as in SETSTRA**: no account, no server, StoreKit 2 directly, no analytics, App Store label "Data Not
  Collected". The AI uses the person's own key or Ollama, after a consent screen listing what is sent.

## Free and Pro

| Free: the whole archive | Pro: As-Built in the field and with a team |
|---|---|
| Everything in PARITY.md, on iPhone, iPad and Mac | **Team sharing**: share an asset, a site or the whole archive with colleagues through iCloud (CKShare), with read-only or edit access |
| iCloud sync across your own devices | **Site visit mode**: start a visit at an asset (or let geofencing offer it), every capture files itself there, a Live Activity shows it, finishing drafts the report |
| Import from camera, Photos, Files and folders | **Folder watching on the Mac**: a NAS or Dropbox folder imported as photos land in it (the web app's scheduled scan) |
| Drawing sets split and read on the device | **Markup**: Apple Pencil or finger redlines on photos and PDF drawings, saved as a new revision |
| Search inside PDFs and scans (OCR) | **Inspection checklists** per asset type, with photos per item, a signature and a PDF report |
| CSV export, demo archive | **AI assistant** (below) |
| Home Screen widget: inspections due | All widgets, Lock Screen widgets, Control Center capture, Shortcuts and Siri, a Share extension |
| Spotlight search of assets and drawings | **Measure** (LiDAR/AR), **compare revisions**, **dossier export** (an asset as one PDF), CSV/zip import |

**Price**, following SETSTRA: **A$4.99 a month or A$49.99 lifetime**, launched at an introductory A$2.99 / A$29.99, with
Family Sharing. One purchase covers iPhone, iPad and Mac (one bundle ID). Brad's call before launch.

### The AI assistant (Pro), as in SETSTRA's AI coach

Bring your own model: **Claude**, **ChatGPT** or **Ollama** on your own network. The key stays in the Keychain on the device, and the app calls the provider directly, with no SDK and no As-Built
server. On Apple Intelligence devices, Apple's on-device model handles the small jobs, free and offline.

- **Ask the archive**: "When was the Reservoir 2 roof last inspected, and show me photos of the valves." The assistant
  uses AsBuiltKit's search, assets, inspections and drawings as tools on the device, then answers with links into the app.
- **Draft the site visit report** from the visit's photos, voice notes and checklist. You edit it, and only then is it
  saved to the asset.
- **Voice notes to observations**: dictate on site; on-device speech recognition transcribes it and the model turns it
  into observations, tags and follow-ups for you to confirm.
- **Spot defects**: suggest tags (corrosion, cracking, leaks, vegetation, damage) for new photos. Suggestions only,
  never filed without a tap.
- **Ask a drawing set**: "Which sheet shows the inlet valve chamber?", answered from the sheets' title blocks and OCR text.
- **Rules**: AI proposes and you accept. It never changes the archive by itself, and it gives guidance, not engineering
  sign-off. A consent screen for each provider lists exactly what is sent (the assets and files in question, never
  credentials). Photos go to cloud providers only when the person turns that on.

## Releases

### 0.1: server-free foundation
SwiftData + iCloud, on-device import and filing, the whole archive (PARITY.md), demo archive; Xcode Cloud scripts and
SETSTRA versions.

### 0.2: Pro, first features
StoreKit 2 Pro (monthly and lifetime, Restore, Family Sharing, Pro for TestFlight testers), ported from SETSTRA. Ask
your archive and drafted site visit reports with the bring-your-own assistant (Claude, ChatGPT or Ollama, consent
first, key in the Keychain). A watched folder on the Mac.

### TestFlight ✅
Brad connected Xcode Cloud (docs/xcode-cloud.md): its Pull Requests check replaced the interim GitHub build, and `main`
goes to TestFlight (0.2.0 build 2 was the first).

### 0.3: native polish (Free)
The inspections-due widgets (Home Screen and Lock Screen), Spotlight, `asbuilt://` links to records, drag and drop,
the Mac's menus and keyboard shortcuts and a Settings window, What's New built from the release notes, VoiceOver
labels on the gallery.

### 0.4: native polish, continued (Free, this release)
Records in their own windows (Mac and iPad), the first-run tour, Dynamic Type for thumbnails, grids and inspections,
the string catalogue ready to translate, and the icon split into Icon Composer layers for the final Liquid Glass icon
(Brad picks the concept and saves it in Icon Composer on the Mac).

### 0.5: fixes from the field (Free)
What the first TestFlight builds on real devices turn up, a VoiceOver and Dynamic Type check on a device, and the
first translation if one is wanted.

### 0.6: team sharing (Pro)
Share an asset, a site or the whole archive with colleagues through iCloud (CKShare), read-only or with edits. SwiftData
doesn't sync shared databases, so this needs the records on Core Data with NSPersistentCloudKitContainer, or CloudKit
directly: a design choice to make first.

### 0.7: more from the assistant (Pro)
Describe photos and suggest tags (sending pictures, with their own consent); voice notes to observations; drawing-set
Q&A; Apple's on-device model for small jobs, free and offline.

### 0.8: field (Pro)
Site visit mode with the Live Activity; inspection checklists and PDF reports; Pencil markup saved as revisions.

### 0.9 and later (Pro)
LiDAR measure, revision compare, dossier export, CSV/zip import, an Apple Watch companion (inspections due, voice
notes, site visit controls).

### 1.0: the App Store
The listing, screenshots, privacy policy and support pages (like SETSTRA's `docs/`), App Review notes (the demo
archive needs no login), then submission. Only then does the version go to 1.0.

## On hold

- **Importing from an Engineering Archive server**: a one-off import over its API, for people moving from the web app.
  Not before 1.0: it's the only thing that would talk to a server.
