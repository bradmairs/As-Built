#!/bin/sh
# Xcode Cloud runs this after cloning, for every workflow (docs/xcode-cloud.md).
#
# On a pull request (the "Pull requests" workflow), it's As-Built's CI: the quick checks and AsBuiltKit's tests here,
# then Xcode Cloud builds the iPhone/iPad and Mac apps. A failure stops the build, and the pull request's check goes red.
#
# Every time: the .xcodeproj isn't committed, so make it from project.yml, with Xcode Cloud's own build number (each
# TestFlight build needs a higher one).
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"

if [ -n "$CI_PULL_REQUEST_NUMBER" ]; then
  echo "Pull request #$CI_PULL_REQUEST_NUMBER: checks and AsBuiltKit tests"
  scripts/check.sh
  swift test --package-path Packages/AsBuiltKit
fi

brew install xcodegen
if [ -n "$CI_BUILD_NUMBER" ]; then
  sed -i '' "s/CURRENT_PROJECT_VERSION: \"[0-9]*\"/CURRENT_PROJECT_VERSION: \"$CI_BUILD_NUMBER\"/" project.yml
fi
xcodegen generate
