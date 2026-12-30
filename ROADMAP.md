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

**The rule.** Free is everything needed to get records in, keep them, find them, see them and get every one of them
back out: capture and import, filing, review, search (including OCR), the dashboard, the full-screen viewer, download,
share and CSV export. Pro **makes something new** from the archive, or saves time at scale: documents it generates,
field workflows, automation, teams and the assistant. The test for every Pro idea: if someone stops paying, do they lose
anything they made or saved? It must be no. A dossier, a marked-up revision or a report made with Pro is an ordinary
file in the archive afterwards, free to open, download and export like any other.

| Free: the whole archive | Pro: makes more of it, in the field and with a team |
|---|---|
| Everything in PARITY.md, on iPhone, iPad and Mac | **Asset dossiers** (0.5): an asset as one handover PDF (details, inspection, parts, registers, photos, current drawings) |
| iCloud sync across your own devices | **Revision compare** (0.13): two revisions of a drawing overlaid, the changes highlighted |
| Import from camera, Photos, Files and folders | **Markup** (0.14): Apple Pencil, finger or mouse redlines on photos and drawings, saved as a copy beside the original |
| The dashboard's widgets, saved searches | **Site visit mode**: start a visit at an asset (or from the alert when you arrive, 0.17), every capture files itself there, a Live Activity shows it, finishing drafts the report |
| View any photo, video, drawing or file full screen; download, share | **Inspection checklists** per asset type, with photos per item, a signature and a PDF report |
| Drawing sets split and read on the device | **Asset labels** (0.12): print a sheet of QR labels; scanning one on site opens the asset |
| Search inside PDFs and scans (OCR) | **Branded documents**: your logo and title block on dossiers, reports and checklists |
| CSV export, a backup to restore from, demo archive | **Rules**: auto-file and auto-tag by folder, place or camera, beyond the free GPS and folder matching |
| Home Screen widget: inspections due | **Weekly digest**: a local notification summarising new defects, overdue inspections and items to review |
| Spotlight search of assets and drawings | **Team sharing**: an asset, a site or the whole archive with colleagues through iCloud (CKShare) |
| | **AI assistant** (below), **folder watching on the Mac**, more widgets and Shortcuts, **LiDAR** measuring and 3D scans (0.17) |

Not Pro, on purpose: viewing and downloading originals, export, search, the dashboard, sync between your own devices,
and anything that only shows the archive back to its owner. Those are the core of the tool.

**Price**, following SETSTRA: **A$4.99 a month or A$49.99 lifetime**, launched at an introductory A$2.99 / A$29.99, with
Family Sharing. One purchase covers iPhone, iPad and Mac (one bundle ID). Brad's call before launch.

### As-Built Assistant (Pro), as in SETSTRA's AI coach

Bring your own model: **Claude**, **ChatGPT** or **Ollama** on your own network. The key stays in the Keychain on the device, and the app calls the provider directly, with no SDK and no As-Built
server. On Apple Intelligence devices, Apple's on-device model handles the small jobs, free and offline.

- **Ask the archive**: "When was the Reservoir 2 roof last inspected, and show me photos of the valves." The assistant
  uses AsBuiltKit's search, assets, inspections and drawings as tools on the device, then answers with links into the app.
- **Draft the site visit report** from the visit's photos, voice notes and checklist. You edit it, and only then is it
  saved to the asset.
- **Voice notes to observations**: dictate on site; on-device speech recognition transcribes it and the model turns it
  into observations, tags and follow-ups for you to confirm.
- **Spot defects**: suggest tags (corrosion, cracking, leaks, vegetation, damage) for new photos. Suggestions only,
  never filed without a tap. (0.16: tags new photos by itself, if that's turned on.)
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

### 0.4: native polish, continued (Free)
Records in their own windows (Mac and iPad), the first-run tour, Dynamic Type for thumbnails, grids and inspections,
the string catalogue ready to translate, and the icon split into Icon Composer layers for the final Liquid Glass icon
(Brad picks the concept and saves it in Icon Composer on the Mac). 0.4.1: the Surveyed A icon.

### 0.5: the dashboard's widgets, a real viewer, dossiers
The Engineering Archive's widget dashboard; every photo, video, drawing and file opens full screen (zoom, paging) and
downloads; dark mode and a livelier, more colourful UI; the Gallery's date range and saved searches; a much bigger demo
archive with drawn photos, sheets and documents; asset dossiers (Pro). Built on a Mac session as "0.3.0" (PR #7) while
main shipped 0.3 and 0.4, then merged onto them. Fixes from the first TestFlight builds on real devices follow as 0.5.x,
with a VoiceOver and Dynamic Type check on a device.

### 0.6: parity
More of the Engineering Archive on the device: asset service areas on the Map, places picked on a map (assets and
photos), bulk file review, drawings made from files typed Drawing, empty drawing fields filled from the title block,
asset CSV import, zip exports (an asset, everything), the files register, and the assistant's document tools (Pro).
0.6.x: fixes from devices.

### On hold (Brad, 2026-12-22): team sharing (Pro)
Share an asset, a site or the whole archive with colleagues through iCloud (CKShare), read-only or with edits. SwiftData
doesn't sync shared databases, so this needs the records on Core Data with NSPersistentCloudKitContainer, or CloudKit
directly: a design choice to make first.

### 0.7: the assistant sees photos (Pro)
Describe a photo, or a selection, and suggest a caption, tags, a name and its asset. Ask a drawing set. Pictures have their own consent.
Still to come in 0.7.x: voice notes to observations; Apple's on-device model for small jobs, free and
offline.

### 0.8: field (Pro)
Inspection checklists for each type of asset, with notes and photos per check and a PDF report.

### 0.12: on site
QR labels (Pro) and scanning them (free), reminders when inspections fall due, photos added from an asset's page, and search
through whole documents, Word, Excel and PowerPoint included.

### 0.13: keep it safe
Revision compare (Pro), and an export that can be restored (free).

### 0.14: mark it up
Markup on photos and drawings (Pro), and signatures on inspection reports.

### 0.15: on site
Site visits (Pro). Still to come: the Live Activity, which needs the widgets back (docs/xcode-cloud.md, step 7).

### 0.16: photos that tag and name themselves
Automatic tags on the device (free), names for everything on an asset (Pro), As-Built Assistant's name and mark, filing
that leaves things in Review, and Apple's Liquid Glass on iOS 26 and macOS 26.

### 0.17: measure it
A page for site visits with one timeline, arrival alerts, and the LiDAR sensor: distances, heights, runs, areas and 3D
scans (all Pro; what they make opens for everyone).

### Later (Pro)
An Apple Watch companion (inspections due, voice
notes, site visit controls).

### 1.0: the App Store
The listing, screenshots, privacy policy and support pages (like SETSTRA's `docs/`), App Review notes (the demo
archive needs no login), then submission. Only then does the version go to 1.0.

## On hold

- **Importing from an Engineering Archive server**: a one-off import over its API, for people moving from the web app.
  Not before 1.0: it's the only thing that would talk to a server.
