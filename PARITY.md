# Parity with the Engineering Archive web app

As-Built **1.1.0** covers Engineering Archive **2.4.1**. ✅ native · 🟡 partly · ⏳ planned · 🌐 stays web-only (why).
Update this table in every port (docs/porting.md).

| Web app | As-Built | Notes |
|---|---|---|
| Sign in, two-factor code | ✅ | Same accounts, session cookie kept between launches. |
| Dashboard | 🟡 | Greeting, needs-attention chips, totals, 30-day activity chart, latest photos, inspections, assets by type, scan buttons. ⏳ storage gauges, organisation rings, recent audit activity. |
| Gallery | 🟡 | Grid, infinite scroll, search, filters (photo/video, tag, dates, not on an asset), multi-select bulk assign/tag/trash. ⏳ saved searches. 🌐 CSV export. |
| Photo/video detail | ✅ | Zoomable photo, video playback, details, map, asset, tags, rename, review, AI describe/name, trash, share/save original. ⏳ move pin to set location. |
| Review queue | 🟡 | Assign (or accept AI's asset) and done. ⏳ bulk review. |
| Map | 🟡 | Assets (in type colour) and geotagged photos/videos, your location. ⏳ service-area outlines, drag to relocate. |
| Assets | 🟡 | By type, search, detail with sub-assets, photos, drawings, files, Obsidian notes, map, inspections, mark inspected, new asset (with current location), edit (incl. parent, interval, move pin here), delete. ⏳ asset types, site visit reports, share links. 🌐 CSV import/export, zip export. |
| Files | 🟡 | List, search (incl. text inside), to-review filter, Quick Look, share/save, assign, mark reviewed, AI summary, revisions, OCR text. ⏳ organise/rename, link revisions, run OCR. |
| File review page | 🟡 | Via Files → To review. ⏳ suggested names and organise. |
| Drawings | 🟡 | Register with discipline/status filters, sets in progress, detail, Quick Look, revisions, assets, notes. ⏳ new/edit drawing, upload, drawing-set upload and review, AI naming. |
| Search | ✅ | Everything at once, as you type, and Ask (the server's AI search). |
| Upload | ✅ | Camera (iPhone/iPad), Photos library, documents and drawings from Files/Finder, onto an asset, with current location. |
| Account | ✅ | Password, two-factor setup (QR) and turning it off, signed-in devices, sign out. |
| Obsidian note links | ✅ | Open, add and remove, on assets and drawings. |
| Duplicates | ✅ | Groups with wasted space; keep one and trash the rest (admins). |
| Users, Audit log, Trash, Integrations (API keys), Backup | 🌐 | Admin and server tools, used rarely, on a desk: kept in the web app. |
| Public share page | 🌐 | For guests without an account; they use a browser. |
| Scans | ✅ | Start a media or files scan (admin), from the Dashboard. |
