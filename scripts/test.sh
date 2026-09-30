#!/bin/bash
# Run the queue logic tests. No host app, so this never asks for Reminders access.
set -uo pipefail

cd "$(dirname "$0")/.."

xcodegen generate --quiet || exit 1
xcodebuild \
    -project Next.xcodeproj \
    -scheme Next \
    -derivedDataPath build/DerivedData \
    -destination 'platform=macOS' \
    test 2>&1 \
    | grep -E '✔ Test run|✘|↳ .*(→|==|!=)|\.swift:[0-9]+:[0-9]+: error:|TEST (SUCCEEDED|FAILED)'
exit "${PIPESTATUS[0]}"
