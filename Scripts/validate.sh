#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift test
swift build -c release --arch arm64
"$ROOT/Scripts/build-app.sh"

APP="$ROOT/dist/External Display Only.app"
test -x "$APP/Contents/MacOS/ExternalDisplayOnly"
test "$(plutil -extract LSMinimumSystemVersion raw "$APP/Contents/Info.plist")" = "10.15"
test "$(plutil -extract LSUIElement raw "$APP/Contents/Info.plist")" = "true"
echo "Validation complete. Hardware hot-plug testing is still required."
