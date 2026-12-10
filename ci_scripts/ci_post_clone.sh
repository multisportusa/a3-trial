#!/bin/sh
# Xcode Cloud post-clone (Apple: runs after the clone; may install an additional tool). Generates the project, which
# git does not hold (project.yml is the source). The broker key comes from a secret workflow variable, never from git.
set -eu
cd "${CI_PRIMARY_REPOSITORY_PATH:-$(dirname "$0")/..}"
# Xcode Cloud builds with the Xcode the checks are pinned to (P6 C6; v2.5 review m4d). CI_WORKFLOW is set by Xcode Cloud only.
PIN="Xcode 27.2"
if [ -n "${CI_WORKFLOW:-}" ] && [ "$(xcodebuild -version | head -1)" != "$PIN" ]; then echo "error: Xcode Cloud uses $(xcodebuild -version | head -1), pinned: $PIN"; exit 1; fi
command -v xcodegen >/dev/null || brew install xcodegen
if [ -n "${BROKER_API_KEY:-}" ]; then printf 'BROKER_API_KEY = %s\n' "$BROKER_API_KEY" > Config/Secrets.xcconfig; fi
xcodegen generate
# Xcode Cloud resolves packages only from a committed Package.resolved (review m7): put the pinned one in the generated project.
mkdir -p LondonCommuter.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
cp ci_scripts/Package.resolved LondonCommuter.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
