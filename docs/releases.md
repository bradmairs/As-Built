# Releases and versions

As-Built has one version, in [`/VERSION`](../VERSION), **Section.Feature.Fix** like the Engineering Archive, SirisOS and
SirisAI. It is the App Store version (`MARKETING_VERSION` in `project.yml`); CI's Version check fails if the two differ.

- **Fix** (`scripts/bump-version.sh fix`): a fix or minor change, or an API-only port.
- **Feature** (`scripts/bump-version.sh feature`): a new or ported feature.
- **Section** (`scripts/bump-version.sh section`): a significant new section.

As-Built's version is its own. Which Engineering Archive release it matches is in [`/UPSTREAM_VERSION`](../UPSTREAM_VERSION)
and in each release's notes.

Merging a `VERSION` change to main tags `v<version>` and publishes the GitHub release from `docs/releases/<version>.md`.
An App Store or TestFlight build is a separate, manual step from Xcode (README).
