#!/bin/sh
# Xcode Cloud post-clone (Apple: runs after the clone; may install an additional tool). Generates the project, which
# git does not hold (project.yml is the source). The broker key comes from a secret workflow variable, never from git.
set -eu
cd "${CI_PRIMARY_REPOSITORY_PATH:-$(dirname "$0")/..}"
command -v xcodegen >/dev/null || brew install xcodegen
if [ -n "${BROKER_API_KEY:-}" ]; then printf 'BROKER_API_KEY = %s\n' "$BROKER_API_KEY" > Config/Secrets.xcconfig; fi
xcodegen generate
