# Releases

As-Built uses SETSTRA's version rule: **Section.Feature.Fix**, staying on **0.x until it's on the App Store**.

- `scripts/bump-version.sh fix|feature|section` in every pull request: `VERSION`, `project.yml`'s `MARKETING_VERSION`
  and build number, and a new `docs/releases/<version>.md` to fill in (what changed, then `## Engineering Archive`:
  which upstream release it matches).
- `scripts/check.sh` checks they agree; Xcode Cloud runs it on every pull request.
- After merging, Brad runs `scripts/release.sh` on his Mac to tag `v<version>` and publish the GitHub release (0.x
  releases are marked pre-release). Xcode Cloud sends `main` to TestFlight.

1.0.0 was the first, server-client build (December 2026). It was replaced by the server-free rebuild, which restarted
at 0.1.0 under SETSTRA's rule; its tag stays for history.
