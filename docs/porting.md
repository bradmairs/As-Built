# Porting an Engineering Archive release

As-Built has no server, so a port moves the server's work onto the device as well as the screens.

1. **Read the release**: its notes (the issue carries them; their `## As-Built` section says what the native apps
   need) and its diff in `bradmairs/Engineering-Archive`.
2. **Server logic → AsBuiltKit.** Rules in `backend/src/services/*` and routes become functions on `Archive` (or a new
   file in `AsBuiltCore`), Foundation only. Port the server's tests as Swift tests, with the same expected values.
   Run `scripts/test-kit.sh`.
3. **Schema → records.** A new Prisma column becomes a field with a default on the matching `AsBuiltCore` struct (older
   records still decode). A new table becomes a new struct, a `Kind` case and a dictionary on `Archive`, saved by
   `Store.persist`.
4. **Server-side processing → Apple frameworks** in the app (`Importer.swift`): ImageIO for EXIF, AVFoundation for
   video, Vision for OCR, PDFKit for PDFs, CLGeocoder for place names, CryptoKit for checksums. The server's own AI
   (Ollama) becomes the Pro assistant, bring-your-own, with consent.
5. **Pages → native screens** in `AsBuilt/Features`. Use the system: camera, Photos, Files, Quick Look, MapKit, share
   sheet, drag and drop, menus on the Mac.
6. **No native equivalent?** (users, roles, sign-in, API keys, server settings): mark it in PARITY.md with the reason.
7. Update PARITY.md and `UPSTREAM_VERSION`, bump the version (`feature` for a ported feature), say which release it
   matches in the release notes, and close the issue from the pull request.
