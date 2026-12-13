#!/bin/bash
# Local release checks. No playback, login item changes or network calls.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/Scripts/config.sh"
cd "$ROOT"

swift build -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors
swift test -c release
# This interleaving needs a render callback hook compiled out of the release binary.
swift test --filter MixerTests.testIsSilentIsFalseWhileATakenPlayIsUnreported
"$ROOT/Scripts/build-app.sh"

TEMP="$(mktemp -d "build/.verify.XXXXXXXX")"
trap 'rm -rf "$TEMP"' EXIT
ditto -c -k --keepParent "build/$APP_NAME.app" "$TEMP/app.zip"
ditto -x -k "$TEMP/app.zip" "$TEMP/unpacked"
APP="$TEMP/unpacked/$APP_NAME.app"
codesign --verify --strict "$APP"
cmp Content/evidence.json "$APP/Contents/Resources/evidence.json"
"$APP/Contents/MacOS/$APP_NAME" --snapshot "$TEMP/screens"
mkdir -p build/snapshots
for image in "$TEMP/screens/"*.png; do
    test -s "$image"
    cp "$image" build/snapshots/
done
echo "Verified app archive and rendered screens in build/snapshots"
