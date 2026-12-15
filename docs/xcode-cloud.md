# Xcode Cloud (Brad, once)

As-Built is compiled, tested and sent to TestFlight by Xcode Cloud, as SETSTRA is. Cloud sessions can't do this part;
it needs App Store Connect and Xcode on the Mac.

1. **App ID and iCloud.** developer.apple.com → Identifiers: register `com.bradmairs.asbuilt` with iCloud (CloudKit)
   and Push Notifications, and create the container `iCloud.com.bradmairs.asbuilt`. Team 8AG49S8DFT.
2. **App Store Connect:** New App → **As-Built**, platforms iOS and macOS, bundle ID `com.bradmairs.asbuilt`, SKU e.g.
   `asbuilt`. Privacy: Data Not Collected.
3. **Connect the repo:** on the Mac, `git clone`, `brew install xcodegen && xcodegen`, open `AsBuilt.xcodeproj`, then
   Product → Xcode Cloud → Create Workflow, and grant access to `bradmairs/As-Built` on GitHub.
4. **Workflows**, the same two as SETSTRA:
   - **Pull requests**: start on pull request changes (any branch → `main`); actions: Build `AsBuilt-iOS` (iOS) and
     `AsBuilt-macOS` (macOS). `ci_scripts/ci_post_clone.sh` runs `scripts/check.sh` and AsBuiltKit's tests first. Its
     result is the pull request's check.
   - **Release to TestFlight**: start on changes to `main`; actions: Archive both schemes; post-action: TestFlight
     (internal testing) for each.
5. **CloudKit schema:** after the first TestFlight build has synced something, CloudKit Console → the container →
   Deploy Schema Changes to Production, before an App Store release (otherwise the store build can't sync).
6. Tell a session it's done: it deletes `.github/workflows/build.yml` (the interim check) in its next pull request.

After each merge that changes `VERSION`: `git pull && scripts/release.sh` (tags and publishes the GitHub release).
