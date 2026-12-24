# Xcode Cloud (Brad, once)

**Done 2026-12-16.** Steps 1–4 are set up; 5 and 6 are still to do before the App Store release. The Xcode Cloud
product is called **AsBuilt-iOS** (Xcode named it after the scheme) and covers both apps. Its next build number was
set to 3, above the 0.2.0 (2) builds uploaded by hand. Workflows can only be given schemes in Xcode (Integrate →
Manage Workflows): `AsBuilt.xcodeproj` isn't committed, so App Store Connect's website has no schemes to offer.

As-Built is compiled, tested and sent to TestFlight by Xcode Cloud, as SETSTRA is. Cloud sessions can't do this part;
it needs App Store Connect and Xcode on the Mac.

1. **App ID and iCloud.** developer.apple.com → Identifiers: register `com.bradmairs.asbuilt` with iCloud (CloudKit)
   and Push Notifications, and create the container `iCloud.com.bradmairs.asbuilt`. Team 8AG49S8DFT.
2. **App Store Connect:** New App → **As-Built**, platforms iOS and macOS, bundle ID `com.bradmairs.asbuilt`, SKU e.g.
   `asbuilt`. Privacy: Data Not Collected.
   In-App Purchases: the subscription group **As-Built Pro** with `com.bradmairs.asbuilt.pro.monthly` (auto-renewable,
   1 month) and the non-consumable `com.bradmairs.asbuilt.pro.lifetime`, both Family Sharing, prices per ROADMAP.md.
   Until they're approved, TestFlight testers use the "Unlock Pro for testing" switch; Xcode runs use
   `StoreKit/AsBuilt.storekit`.
3. **Connect the repo:** on the Mac, `git clone`, `brew install xcodegen && xcodegen`, open `AsBuilt.xcodeproj`, then
   Integrate → Create Workflow (or the Report navigator's Cloud tab → Get Started), and grant access to `bradmairs/As-Built` on GitHub.
4. **Workflows**, the same two as SETSTRA:
   - **Pull requests**: start on pull request changes (any branch → any branch, so stacked ones are checked too; since 24 December 2026); actions: Build `AsBuilt-iOS` (iOS) and
     `AsBuilt-macOS` (macOS). `ci_scripts/ci_post_clone.sh` runs `scripts/check.sh` and AsBuiltKit's tests first. Its
     result is the pull request's check.
   - **Release to TestFlight**: start on changes to `main`; actions: Archive both schemes; post-action: TestFlight
     (internal testing) for each.
5. **CloudKit schema:** after the first TestFlight build has synced something, CloudKit Console → the container →
   Deploy Schema Changes to Production, before an App Store release (otherwise the store build can't sync).
6. **Before submitting to App Review:** take `TESTERS_GET_PRO` out of the Release configuration in `project.yml` for that
   build, so the review copy has no free-unlock switch (SETSTRA's rule).
7. **The widgets' App ID and App Group.** Xcode Cloud can't register a new App ID, App Group or capability (SETSTRA's
   lesson). The widgets need two, so from 0.3.0 to 0.5.0 every iOS TestFlight archive failed at "Exporting for App
   Store Distribution". 0.5.1 pauses the widgets (`scripts/widgets.sh status` says "off") so TestFlight works again.
   To bring them back, register both once, either way:
   - **On developer.apple.com** (Certificates, Identifiers & Profiles → Identifiers): add an **App Group**
     `group.com.bradmairs.asbuilt`; on the App ID `com.bradmairs.asbuilt` turn on **App Groups** and pick that group;
     add an **App ID** `com.bradmairs.asbuilt.widgets` (an app extension) with **App Groups** on and the same group.
   - **Or from the Mac**: `scripts/widgets.sh on && xcodegen`, then archive once with automatic signing:
     `xcodebuild -project AsBuilt.xcodeproj -scheme AsBuilt-iOS -destination 'generic/platform=iOS' archive
     -archivePath /tmp/AsBuilt.xcarchive -allowProvisioningUpdates` (it registers them for you).

   Then `scripts/widgets.sh on`, bump with `scripts/bump-version.sh fix`, and merge it in a pull request: the next
   TestFlight build has the widgets.
8. ~~Delete the interim GitHub check~~: done, Xcode Cloud now checks pull requests.

After each merge that changes `VERSION`: `git pull && scripts/release.sh` (tags and publishes the GitHub release).
