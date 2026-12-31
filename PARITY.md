# Parity with the Engineering Archive web app

As-Built **0.15.0** covers Engineering Archive **2.10.0**, server-free. ✅ native · 🟡 partly · ⏳ planned · 🚫 no
equivalent without a server (why). Update this table in every port (docs/porting.md).

| Web app | As-Built | Notes |
|---|---|---|
| Media scan of a NAS folder | ✅ | Add → From a folder: photos and videos in it and its subfolders, folder names kept for matching. Pro: a watched folder on the Mac, looked at every few minutes (the web app's scheduled scan). |
| EXIF, video metadata, thumbnails, checksums, place names | ✅ | On the device (ImageIO, AVFoundation, CryptoKit, Apple's geocoder). |
| Asset matching (GPS radius, folder names) | ✅ | AsBuiltKit, same rules; radius in Settings. |
| Dashboard | ✅ | The web app's widgets: a greeting with what needs attention, totals with 30-day sparklines, 30-day activity, organisation rings (reviewed, filed, drawings with a sheet), assets by type, latest photos, inspections timeline, storage with the largest assets, recent drawings and recent activity. |
| Gallery | ✅ | Grid, search, kind/asset/tag/not-filed/date-taken filters with chips, saved searches, multi-select bulk file/tag/trash, full-screen viewer that pages through the grid. |
| Photo/video detail | ✅ | Photo, video playback, details, map, asset, caption, tags, rename to asset and date, review, trash, share. Full screen with pinch and double-tap zoom; download to Files, a folder or Photos. |
| Review queue | ✅ | Photos and videos, with the files waiting at the top; its count includes both, as the web app's dashboard does. With bulk file, name and mark reviewed. Filing something leaves it in Review until it's marked reviewed, and it can be put back (2.10). |
| Automatic tags (2.10) | ✅ | The server's list and rules (`AutoTags`). Free: Vision on the device, words on signs, and captions. Pro, off until turned on: As-Built Assistant describes and tags each new photo. |
| Map | ✅ | Assets in type colour and symbol, photos as thumbnails, service areas shaded in type colour, places picked on the map (assets and photos). |
| Assets and types | ✅ | Tree, search, type filter, detail (parts, photos incl. parts, drawings, files, notes, map, inspection), new/edit/delete, types with colour and symbol. |
| Inspections | ✅ | Interval, last inspected, due/overdue, mark inspected, and a history of each one's date, condition, notes and photos; before-and-after photos (2.7). Beyond the web app, Pro: checklists carried out on site, with a PDF report. |
| Files | ✅ | Import, text inside (PDF text, OCR), category, asset, revision label, revision chains, notes, review (one at a time or in bulk: mark reviewed, file on an asset), rename, view full screen, download, share/open, trash. Pro: suggested names and summaries from the assistant (text only). |
| Drawings and drawing sets | ✅ | Register, discipline/status filters, group by set, detail, revisions, applies-to assets and types, new/edit, PDF set split with title-block reading, sheets viewed full screen (vector, zoomable) and downloaded, drawings made from files typed Drawing, empty fields filled from the title block. Pro: the assistant reads a sheet into its empty fields and names a set (text only). |
| Pins on drawings (2.8) | ✅ | A note or photo on a spot of a sheet, numbered, resolved, found by search. |
| QR labels (2.7) | ✅ | Pro: a PDF for common label sheets. Scanning is free, in the app or with the camera, and the web app's labels work too. |
| Overdue notifications (2.5) | ✅ | Local notifications, once per due date, off until turned on in Settings. |
| Search | ✅ | Every word across assets, photos, files (incl. the text inside PDFs, Word, Excel and PowerPoint, up to 200,000 characters) and drawings, with the words around each match. |
| Obsidian note links | ✅ | Add, open and remove, on assets and drawings. |
| Duplicates | ✅ | Groups by checksum, keep oldest, trash extras. |
| Trash | ✅ | Restore, empty, kept for a set number of days. |
| CSV export, zip export | ✅ | Assets, photos, drawings and files, from Settings; asset CSV import (matched by name, updates existing); an asset's photos and files as a zip, and the whole archive as a zip. |
| Ask, summaries (server's Ollama) | ✅ Pro | Ask your archive and drafted site visit reports, with the person's own Claude, ChatGPT or Ollama. Photos described and named on request (one, a selection, or everything on an asset) with a caption, tags, a name and a likely asset; pictures have their own consent. The web app does this for every photo on each scan; here only the ones you pick, unless new photos are turned on. |
| Site visit reports | ✅ Pro | A visit files what's captured on its asset, and finishing it drafts the report on the device (0.15). The assistant can draft it too. Saved to the asset as a PDF. |
| LiDAR measuring, 3D scans, arrival alerts | ✅ Pro, native only | iPhone Pro and iPad Pro (0.17). Measurements are on the photo (`MediaItem.measurements`); a scan is a USDZ file in the Model category. The web app has no equivalent. |
| Upload from phone | ✅ | Camera, Photos, Files/Finder. |
| Sign in, two-factor, users and roles, sessions, audit log | 🚫 | No account: the archive is the person's own, protected by their device and Apple ID. Sharing with a team is Pro (iCloud sharing). |
| Integrations (API keys), backup, server settings | 🚫 | No server. iCloud keeps the copy; Settings → Export → Everything (zip) is a backup, and Restore puts back what's missing from one. |
| Public share page | 🟡 Pro | An asset dossier (one PDF: details, inspection, parts, drawing and file registers, photos, current drawings), made on the device and sent with the share sheet. ⏳ iCloud sharing. |
| Demo data | ✅ | A water utility's archive (17 assets, 45 photos, 15 drawings and a set, revisions, saved search) with drawn photos, sheets and documents, removable in one tap. |
