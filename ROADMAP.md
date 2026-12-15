# As-Built roadmap

Where As-Built goes from 1.0, and how **Free** and **Pro** split. Each step is a release (Section.Feature.Fix), merged
when CI is green. Work through the open "Port Engineering Archive" issues alongside it: parity with the web app comes
before anything new.

## Principles

- **Everything your server does is free.** The archive is yours, on your hardware, so As-Built never charges for your
  own data or your server's features: browsing, search, upload, review, assets, files, drawings, map, the server's own
  AI (Ollama), and every web feature that's ported. Never hold someone's archive hostage.
- **Pro is what the native app adds on top**: working offline, markup, field workflows, system integrations, and an AI
  assistant on the phone. As in SETSTRA, there's no As-Built server, so Pro has no running cost and a lifetime unlock
  is sustainable.
- **Privacy as in SETSTRA**: StoreKit 2 directly (no RevenueCat), no analytics, App Store privacy label "Data Not
  Collected". AI uses the person's own key or their own Ollama, after a consent screen that lists what is sent.

## Free and Pro

| Free: the whole archive | Pro: As-Built in the field |
|---|---|
| Sign in with 2FA; any number of users and roles | **Several servers** (work, personal, a client's), switching in one tap |
| Dashboard, Gallery, Review, Map, Assets, Files, Drawings, Search | **Offline field mode**: keep assets, their drawings and photos on the device; queue uploads and edits with no signal; sync on return |
| Upload from the camera, Photos and Files, onto an asset, with location | **Site visit mode**: start a visit at an asset (or let geofencing offer it), every capture files itself there, a Live Activity shows the visit, finishing drafts the site visit report |
| Quick Look, share and save any file or drawing | **Markup**: Apple Pencil or finger redlines on photos and PDF drawings, saved back as a new revision |
| Every ported web feature, as it ships | **Inspection checklists** per asset type, with photos per item, a signature and a PDF report |
| The server's AI (describe photos, summaries, OCR, drawing-set naming) | **AI assistant** (below) |
| Home Screen widget: inspections due | All widgets, Lock Screen widgets and Live Activities, Control Center capture |
| Spotlight search of assets and drawings | Shortcuts and Siri ("Add this photo to Pump Station 4"), a Share extension from any app |
| | **Measure**: LiDAR/AR measurements saved with the photo as dimension overlays |
| | **Compare revisions**: two drawing revisions overlaid with the differences highlighted |
| | **Dossier export**: an asset's photos, drawings, files and history as one PDF, built on the device |

**Price**, following SETSTRA: **A$4.99 a month or A$49.99 lifetime**, launched at an introductory A$2.99 / A$29.99, with
Family Sharing. One purchase covers iPhone, iPad and Mac (universal purchase, one bundle ID). Brad's call: check against
SETSTRA's results before launch.

### The AI assistant (Pro), as in SETSTRA's AI coach

Bring your own model: **Claude**, **ChatGPT** or **Ollama** (often the same Ollama the Engineering Archive server already
uses). The key stays in the Keychain on the device, and the app calls the provider directly, with no SDK and no As-Built
server. On Apple Intelligence devices, Apple's on-device model handles the small jobs, free and offline.

- **Ask the archive**: "When was the Reservoir 2 roof last inspected, and show me photos of the valves." The assistant
  calls the server's search, assets, inspections and drawings endpoints as tools, then answers with links into the app.
- **Draft the site visit report** from the visit's photos, voice notes and checklist. You edit it, and only then is it
  saved through the server's reports endpoint.
- **Voice notes to observations**: dictate on site; on-device speech recognition transcribes it and the model turns it
  into observations, tags and follow-ups for you to confirm.
- **Spot defects**: suggest tags (corrosion, cracking, leaks, vegetation, damage) for new photos. Suggestions only,
  never filed without a tap.
- **Ask a drawing set**: "Which sheet shows the inlet valve chamber?", answered from the sheets' title blocks and OCR text.
- **Rules**: AI proposes and you accept. It never changes the archive by itself, and it gives guidance, not engineering
  sign-off. A consent screen for each provider lists exactly what is sent (the assets and files in question, never
  credentials). Photos go to cloud providers only when the person turns that on.

## Releases

### 1.0: the foundation, shipped
Native iPhone, iPad and Mac apps covering the core of the web app; upstream link; CI on a Mac. See PARITY.md.

### 1.1: catching up with the web app (Free), shipped
Gallery tag and date filters and multi-select bulk assign/tag/trash; asset edit and delete; Ask (AI search);
two-factor setup; Duplicates; add and remove Obsidian notes.

### 1.2: the rest of the web app (Free)
New and edited drawings, drawing upload, drawing-set upload and review; file organise, rename, suggested names and
revision links; saved searches; asset types; site visit reports and share links. Moves the remaining 🟡 rows in
PARITY.md to ✅.

### 1.3: native polish (Free)
Spotlight, the inspections-due widget, drag and drop (iPad and Mac), keyboard shortcuts and menus on the Mac, several
windows, a Settings window, state restoration, accessibility pass (VoiceOver, Dynamic Type), localisation-ready strings.
Also the Faceted A icon (or another concept) redrawn as a final vector icon with Liquid Glass layers.

### 1.4: TestFlight
Xcode Cloud workflows as in SETSTRA (Pull requests, Release to TestFlight on merge to main); App Store Connect record
**As-Built**; register the App ID; an internal TestFlight group. **A demo server for App Review**: an Engineering Archive
"demo mode" (sample assets, photos and drawings, read-only, reset nightly). That is an Engineering Archive feature,
built there first.

### 2.0: Pro and the App Store
StoreKit 2 (subscription group plus lifetime non-consumable, Restore Purchases, a paywall that shows price and period),
Pro gating on the device. Ships with: **several servers**, **offline field mode**, **site visit mode** with the Live
Activity, and **all widgets and Shortcuts**. Then the App Store listing, screenshots, privacy policy and support pages,
like SETSTRA's `docs/`.

### 2.1: the AI assistant (Pro)
Bring-your-own Claude/ChatGPT/Ollama with consent screens; Ask the archive; drafted site visit reports; voice notes;
on-device model for small jobs.

### 2.2: markup and inspections (Pro)
Pencil markup on photos and PDFs, saved as revisions; inspection checklists per asset type with PDF reports. This may
need Engineering Archive endpoints (checklist templates and results), built there first and then ported.

### 2.3 and later (Pro)
LiDAR measure, revision compare, dossier export, defect suggestions, drawing-set Q&A, an Apple Watch companion
(inspections due, voice notes, site visit controls), CarPlay-free by design.

## Depends on the Engineering Archive

The native app never changes the server. These need server work first, each with its own Engineering Archive release:

- **Demo mode** for App Review (1.4).
- **Inspection checklist** templates and results (2.2).
- **Offline sync helpers**: a "changed since" query per list, so offline mode syncs only what changed (2.0).
- **Pairing codes**, if passwords and 2FA on the phone prove awkward (as SirisOS did for its apps).
