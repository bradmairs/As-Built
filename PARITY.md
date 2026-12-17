# Parity with the Engineering Archive web app

As-Built **0.3.0** covers Engineering Archive **2.4.2**, server-free. ✅ native · 🟡 partly · ⏳ planned · 🚫 no
equivalent without a server (why). Update this table in every port (docs/porting.md).

| Web app | As-Built | Notes |
|---|---|---|
| Media scan of a NAS folder | ✅ | Add → From a folder: photos and videos in it and its subfolders, folder names kept for matching. Pro: a watched folder on the Mac, looked at every few minutes (the web app's scheduled scan). |
| EXIF, video metadata, thumbnails, checksums, place names | ✅ | On the device (ImageIO, AVFoundation, CryptoKit, Apple's geocoder). |
| Asset matching (GPS radius, folder names) | ✅ | AsBuiltKit, same rules; radius in Settings. |
| Dashboard | 🟡 | Totals, to review, 30-day activity, assets by type, inspections due, recent photos, storage. ⏳ organisation rings. |
| Gallery | ✅ | Grid, search, kind/asset/tag/not-filed filters, multi-select bulk file/tag/trash. ⏳ date range, saved searches. |
| Photo/video detail | ✅ | Photo, video playback, details, map, asset, caption, tags, rename to asset and date, review, trash, share. |
| Review queue | ✅ | With bulk file and mark reviewed. |
| Map | ✅ | Assets in type colour and symbol, photos as thumbnails. ⏳ service-area outlines, drag to relocate. |
| Assets and types | ✅ | Tree, search, type filter, detail (parts, photos incl. parts, drawings, files, notes, map, inspection), new/edit/delete, types with colour and symbol. ⏳ site visit reports, share links. |
| Inspections | ✅ | Interval, last inspected, due/overdue, mark inspected. |
| Files | ✅ | Import, text inside (PDF text, OCR), category, asset, revision label, revision chains, notes, review, share/open, trash. ⏳ suggested names, organise. |
| Drawings and drawing sets | ✅ | Register, discipline/status filters, group by set, detail, revisions, applies-to assets and types, new/edit, PDF set split with title-block reading. ⏳ AI naming (Pro assistant). |
| Search | ✅ | Every word across assets, photos, files (incl. text inside) and drawings. |
| Obsidian note links | ✅ | Add, open and remove, on assets and drawings. |
| Duplicates | ✅ | Groups by checksum, keep oldest, trash extras. |
| Trash | ✅ | Restore, empty, kept for a set number of days. |
| CSV export | ✅ | Assets, photos and drawings, from Settings. ⏳ CSV import, zip export. |
| Ask, summaries (server's Ollama) | ✅ Pro | Ask your archive and drafted site visit reports, with the person's own Claude, ChatGPT or Ollama. ⏳ describe photos and suggest tags (sending pictures needs its own consent). |
| Site visit reports | ✅ Pro | Drafted by the assistant from a visit's photos and notes, saved to the asset. |
| Upload from phone | ✅ | Camera, Photos, Files/Finder. |
| Sign in, two-factor, users and roles, sessions, audit log | 🚫 | No account: the archive is the person's own, protected by their device and Apple ID. Sharing with a team is Pro (iCloud sharing). |
| Integrations (API keys), backup, server settings | 🚫 | No server. iCloud keeps the copy; export from Settings. |
| Public share page | ⏳ | Pro: share an asset's dossier (PDF) or an iCloud share. |
